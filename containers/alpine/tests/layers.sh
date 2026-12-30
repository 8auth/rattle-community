#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/../tools.sh"
image=$1 anywhere=$(realpath "$2") ours=$(realpath "$3") known=$(realpath "$4")

unpack_crane
unpack_base
fetch "$archive" "$work/archive.tar.xz"
echo "$archive_sha256  $work/archive.tar.xz" | sha256sum -c --quiet -
while read -r role repository file sum; do
  [ "$role $file" != "tool ${file#spdx-}" ] || continue
  fetch "$packages/$repository/x86_64/$file" "$work/apks/$file"
  echo "$sum  $work/apks/$file" | sha256sum -c --quiet -
done < "$recipe/packages.lock"
case $image in *@*) ;; *) image=${image%:*}@$(crane digest "$image") ;; esac
mkdir "$work/look"
crane manifest "$image" > "$work/look/manifest"
crane config "$image" > "$work/look/config"
layers=0
for digest in $(python3 -c 'import json, sys; print(*[layer["digest"] for layer in json.load(open(sys.argv[1]))["layers"]])' "$work/look/manifest"); do
  layers=$((layers + 1))
  mkdir "$work/look/$layers"
  crane blob "${image%@*}@$digest" > "$work/blob"
  tar --numeric-owner -tvzf "$work/blob" > "$work/look/names-$layers"
  tar -xzf "$work/blob" -C "$work/look/$layers" --no-same-owner --exclude='dev/*'
done
chmod -R u+rwX "$work/look"
python3 - "$work/look" <<'PY'
import json, sys
look = sys.argv[1]
config = json.load(open(look + "/config"))["config"]
manifest = json.load(open(look + "/manifest"))
if "layers" not in manifest or manifest.get("annotations") != config["Labels"] or any("annotations" in part for part in [manifest["config"], *manifest["layers"]]):
    sys.exit("FAILED: the manifest has annotations that aren't our labels: %s" % manifest.get("annotations"))
print("ok: one manifest and no index, and its annotations are our own labels")
env = dict(entry.split("=", 1) for entry in config["Env"])
wrong = []
if (config["User"], config["WorkingDir"], env["HOME"], env["ANTT_CACHE_DIR"]) != ("rattle", "/work", "/home/rattle", "/home/rattle/.cache/antt/" + config["Labels"]["org.opencontainers.image.version"]):
    wrong.append("the settings aren't those of the user rattle")
if "rattle:x:1000:1000::/home/rattle:/bin/bash\n" not in open(look + "/2/etc/passwd"):
    wrong.append("rattle isn't user 1000")
modes = {}
for layer in (2, 3):
    for line in open(look + "/names-%d" % layer):
        mode, owner, size, day, time, name = line.rstrip("\n").split(None, 5)
        modes[name.split(" -> ")[0].rstrip("/")] = (mode, owner)
wrong += [name + " is another's" for name, wanted in (("home/rattle", "drwxrwxrwt"), ("work", "drwxr-xr-x")) if modes.get(name) not in ((wanted, "1000/1000"),)]
release = {name: fact for name, fact in modes.items() if name.startswith("opt/rattle")}
for name, (mode, owner) in release.items():
    if owner != "0/0" or mode[0] != "l" and (mode[7] != "r" or mode[8] == "w") or (mode[0] == "d" and mode[9] != "x"):
        wrong.append("%s %s %s" % (mode, owner, name))
wrong += [name + " doesn't run for everybody" for name in ("rattle", "cargo-rattle", "antt", "antt-core", "rattle_format") if release["opt/rattle/" + name][0][9] != "x"]
if wrong or not release:
    sys.exit("FAILED: " + "; ".join(wrong[:20]))
print("ok: user 1000 owns /home/rattle and /work, and may read and run, but not change, all %d entries of /opt/rattle" % len(release))
PY
python3 "$recipe/tests/ours.py" "$work/look" "$work/ours" "$work/look/packed" "$work/base" "$work/archive.tar.xz" "$work"/apks/*.apk
cd "$work/look"
{
  LC_ALL=C grep -raoE -f "$anywhere" . || true
  { cat "$work/ours"; printf 'look/manifest\0look/config\0'; printf 'look/names-%s\0' $(seq "$layers"); } | (cd .. && LC_ALL=C xargs -0 grep -aoHE -f "$ours") | sed 's,^look/,./,' || true
} | LC_ALL=C sort | uniq -c | sed 's/^ *//' > "$work/hits"
[ "$layers" -ge 2 ]
cut -f1 "$known" | LC_ALL=C sort | LC_ALL=C comm -13 - <(LC_ALL=C sort "$work/hits") > "$work/new"
if [ -s "$work/new" ]; then
  echo "FAILED: these may be private:"
  cut -c1-300 "$work/new"
  exit 1
fi
echo "ok: $layers layers, their names, history, labels and environment hold nothing private, apart from $(grep -c . "$known") known places in public files"
