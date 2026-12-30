#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/tools.sh"
umask 022
image=$1 destination=$2

unpack_crane
unpack_base
out=$work/out/sources
mkdir -p "$out/apks" "$out/crates"
crane export "$image" - | tar -xOf - opt/8auth/packages.tsv > "$out/packages.tsv"
sh "$recipe/image/alpine-packages.sh" "$(database_of "$work/base")" > "$out/base-packages.tsv"
bash "$recipe/image/alpine-sources.sh" "$branch" "$out/packages" "$out/packages.tsv" "$out/base-packages.tsv"
while read -r role repository file sum; do
  fetch "$packages/$repository/x86_64/$file" "$out/apks/$file"
  echo "$sum  $out/apks/$file" | sha256sum -c --quiet -
done < "$recipe/packages.lock"
fetch_crates "$out/crates"
cp "$recipe/packages.lock" "$recipe/crates.lock" "$out/"
tar --sort=name --format=gnu --numeric-owner --owner=0 --group=0 --clamp-mtime --mtime="@$epoch" -C "$work/out" -cf "$work/sources.tar" sources
crane append -f "$work/sources.tar" -t "$destination:$version-sources" > /dev/null
crane mutate "$destination:$version-sources" -t "$destination:$version-sources" --set-platform linux/amd64 \
  --label "org.opencontainers.image.title=sources of rattle on Alpine" --label "org.opencontainers.image.version=$version" --label "org.opencontainers.image.source=$source" \
  --label "org.opencontainers.image.description=The sources of Alpine's packages in the image $version and in the base under it, the packages themselves, and the sources of the crates in antt" > /dev/null
echo "sources: $(stat -c %s "$work/sources.tar") bytes unpacked, digest $(crane digest "$destination:$version-sources")"
