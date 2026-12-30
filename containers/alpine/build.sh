#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/tools.sh"
umask 022
destination=${1:-}
refuse() { echo "build: $1" >&2; exit 1; }

unpack_crane
unpack_base
while read -r role repository file sum; do
  if [ -f "${APKS:-}/$file" ]; then cp "$APKS/$file" "$work/apks/"; else fetch "$packages/$repository/x86_64/$file" "$work/apks/$file"; fi
  echo "$sum  $work/apks/$file" | sha256sum -c --quiet -
  [ "$role" = tool ] || echo "$work/apks/$file" >> "$work/chosen"
done < "$recipe/packages.lock"
tar -xzf "$work"/apks/apk-tools-static-*.apk -C "$work/bin" --strip-components=1 sbin/apk.static 2> /dev/null
mkdir "$work/spdx"
tar -xzf "$work"/apks/spdx-licenses-text-*.apk -C "$work/spdx" --strip-components=4 usr/share/spdx/text 2> /dev/null

root=$work/root
cp -a "$work/base" "$root"
cp "$root/etc/apk/world" "$work/world"
xargs "$work/bin/apk.static" --root "$root" --no-network --no-cache --no-scripts add < "$work/chosen"
LC_ALL=C sort -u "$work/world" "$recipe/packages.txt" > "$root/etc/apk/world"
grep -qx /bin/bash "$root/etc/shells" || echo /bin/bash >> "$root/etc/shells"
echo 'rattle:x:1000:1000::/home/rattle:/bin/bash' >> "$root/etc/passwd"
echo 'rattle:x:1000:' >> "$root/etc/group"
echo 'rattle:!::0:::::' >> "$root/etc/shadow"
database=$(database_of "$root")

fetch "$archive" "$work/archive.tar.xz"
echo "$archive_sha256  $work/archive.tar.xz" | sha256sum -c -
fetch "$sums" "$work/SHA256SUMS"
grep -E "^$archive_sha256 [ *]${archive##*/}$" "$work/SHA256SUMS" || refuse "upstream's SHA256SUMS names another archive"
mkdir "$work/release"
tar -xJf "$work/archive.tar.xz" -C "$work/release" --strip-components=1 --no-same-owner
(cd "$work/release" && sha256sum --check --quiet SHA256SUMS)
grep -qx "commit $commit" "$work/release/VERSION" || refuse "the archive is of another commit"

own=$root/opt/8auth
mkdir -p "$own"
install -m 755 "$recipe/image/enter.sh" "$own/enter.sh"
install -m 644 "$recipe/image/notices.md" "$recipe/image/NOTICE" "$recipe/recipe.conf" "$recipe/packages.lock" "$own/"
sh "$recipe/image/alpine-packages.sh" "$database" > "$own/packages.tsv"
apk --root "$root" --no-network list -I 2> /dev/null | LC_ALL=C sort > "$work/installed"
sh "$recipe/image/alpine-licences.sh" "$work/installed" "$work/spdx" "$own/licences"
printf 'rattle | %s | Apache-2.0\nantt | %s | Apache-2.0\n' "$release" "$release" > "$work/parts"
SOURCE_DATE_EPOCH=$epoch sh "$recipe/image/sbom.sh" "rattle-$version" "$work/installed" "$work/parts" "$work/release/licenses/rust-crates/README.md" "$work/release/licenses/antt-crates/README.md" > "$own/sbom.spdx.json"
awk '/^P:/ { package = substr($0, 3) } /^[Ma]:/ && !/^[Ma]:0:0:/ { print package, $0 }' "$database" > "$work/owners"
awk '/^P:/ { package = substr($0, 3) } /^[Ma]:/ && !/^[Ma]:0:0:/ { print package, $0 }' "$(database_of "$work/base")" > "$work/owners.base"
diff "$work/owners.base" "$work/owners" || refuse "a package brings files that aren't root's"

cd "$root"
find . -mindepth 1 \( -path ./dev -o -path ./proc -o -path ./sys -o -path ./var/log/apk.log \) -prune -o -print | sed 's,^\./,,' | LC_ALL=C sort > "$work/paths"
while read -r path; do
  old=$work/base/$path
  if [ -L "$path" ]; then [ -L "$old" ] && [ "$(readlink "$path")" = "$(readlink "$old")" ] && continue
  elif [ -d "$path" ]; then [ -d "$old" ] && continue
  elif [ -f "$old" ] && [ ! -L "$old" ] && cmp -s "$path" "$old"; then continue
  fi
  echo "$path"
done < "$work/paths" > "$work/changed"
(cd "$work/base" && find . -mindepth 1 ! -path './dev*' ! -path './proc*' ! -path './sys*' | sed 's,^\./,,' | LC_ALL=C sort) | LC_ALL=C comm -23 - "$work/paths" > "$work/gone"
[ ! -s "$work/gone" ] || { cat "$work/gone"; refuse "the packages removed files of the base"; }
layer() { tar --sort=name --format=gnu --numeric-owner --clamp-mtime --mtime="@$epoch" "$@"; }
grep -vx etc/shadow "$work/changed" > "$work/plain"
layer --no-recursion --owner=0 --group=0 -T "$work/plain" -cf "$work/packages.tar"
layer --owner=0 --group=42 --append -f "$work/packages.tar" etc/shadow
mkdir -p "$work/own/home/rattle" "$work/own/work" "$work/opt/opt"
chmod 1777 "$work/own/home/rattle"
layer -C "$work/own" --owner=1000 --group=1000 --append -f "$work/packages.tar" home/rattle work
mv "$work/release" "$work/opt/opt/rattle"
layer -C "$work/opt" --owner=0 --group=0 -cf "$work/rattle.tar" opt/rattle
cd "$work"

crane registry serve --address 127.0.0.1:5001 --disk "$(mkdir -p "$work/registry" && echo "$work/registry")" > "$work/registry.log" 2>&1 &
for attempt in 1 2 3 4 5 6 7 8 9 10; do curl -fsS http://127.0.0.1:5001/v2/ > /dev/null 2>&1 && break; sleep 1; done
image=127.0.0.1:5001/rattle:$version
gzip -n -k packages.tar rattle.tar
crane append --platform linux/amd64 -b "$base@$base_digest" -f packages.tar.gz -f rattle.tar.gz -t "$image" > /dev/null
label=org.opencontainers.image
crane mutate "$image" -t "$image" --user rattle --workdir /work --entrypoint /opt/8auth/enter.sh --cmd cargo-rattle,--version \
  --env PATH=/opt/rattle:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin --env HOME=/home/rattle --env ANTT_CACHE_DIR=/home/rattle/.cache/antt/$version \
  --label "$label.title=rattle on Alpine" \
  --label "$label.description=8auth's Alpine packaging of the compiler the Rattle Foundation released as v$release. The binaries are theirs, unchanged. Not affiliated with or endorsed by them or by Anthropic. No support. A preview, not audited. x86-64 with AVX2. rattle and rattle_format are static, antt and antt-core run through gcompat. Rattle and AnTT are under Apache-2.0, and the other parts, GPL programs among them, are under their own licences: /opt/8auth/notices.md lists them all." \
  --label "com.8auth.rattle.licenses=Apache-2.0" \
  --label "$label.version=$version" --label "$label.source=$source" --label "$label.url=$source/tree/8auth/containers/alpine" \
  --label "$label.base.name=$base" --label "$label.base.digest=$base_digest" \
  --label "com.8auth.rattle.commit=$commit" --label "com.8auth.rattle.archive.sha256=$archive_sha256" > /dev/null
crane config "$image" > config.json
crane manifest "$image" > inherited.json
python3 - <<'PY'
import json
labels = json.load(open("config.json"))["config"]["Labels"]
manifest = json.load(open("inherited.json"))
if "manifests" in manifest:
    raise SystemExit("build: this is an index and not one image")
for part in [manifest["config"], *manifest["layers"]]:
    part.pop("annotations", None)
manifest["annotations"] = labels
json.dump(manifest, open("manifest.json", "w"), separators=(",", ":"), sort_keys=True)
PY
curl -fsS -X PUT -H "Content-Type: $(python3 -c 'import json; print(json.load(open("manifest.json"))["mediaType"])')" --data-binary @manifest.json "http://${image%%/*}/v2/rattle/manifests/$version"
crane manifest "$image" | cmp - manifest.json || refuse "the registry has another manifest"
digest=$(crane digest "$image")
if [ -n "$destination" ]; then
  crane copy "$image" "$destination:$version" > /dev/null
  [ "$(crane digest "$destination:$version")" = "$digest" ] || refuse "the copy has another digest"
fi
[ -z "${KEEP:-}" ] || { cp -a "$root" "$KEEP/root"; cp "$work/packages.tar" "$KEEP/"; }
crane manifest "$image" | grep -oE '"size": ?[0-9]+' | grep -oE '[0-9]+' | awk 'NR > 1 { sum += $1 } END { printf "compressed: %d bytes\n", sum }'
echo "unpacked: base $(du -sb "$work/base" | cut -f1), packages $(stat -c %s packages.tar), rattle $(stat -c %s rattle.tar) bytes"
echo "digest: $digest"
