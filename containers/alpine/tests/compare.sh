#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/../tools.sh"
kept=$1

unpack_crane
unpack_base
while read -r role repository file sum; do
  case $file in proot-static-*|apk-tools-static-*) fetch "$packages/$repository/x86_64/$file" "$work/apks/$file" ;; *) continue ;; esac
  echo "$sum  $work/apks/$file" | sha256sum -c --quiet -
done < "$recipe/packages.lock"
tar -xzf "$work"/apks/proot-static-*.apk -C "$work/bin" --strip-components=2 usr/bin/proot.static 2> /dev/null
inside() { root=$1; shift; env -u SSL_CERT_FILE "PROOT_TMP_DIR=$work" proot.static -0 -r "$root" -b /etc/resolv.conf -b /dev -b /proc -w / "$@"; }

normal=$work/normal
cp -a "$work/base" "$normal"
echo "=== a normal install, with its scripts"
xargs env -u SSL_CERT_FILE "PROOT_TMP_DIR=$work" "$work/bin/proot.static" -0 -r "$normal" -b /etc/resolv.conf -b /dev -b /proc -w / /sbin/apk add --no-cache < "$recipe/packages.txt" | tail -5
inside "$normal" /sbin/apk upgrade --no-cache | tail -5
describe() {
  (cd "$1" && find . -mindepth 1 \( -path ./dev -o -path ./proc -o -path ./sys -o -path ./opt/8auth -o -path ./var/log/apk.log \) -prune -o -printf '%y %m %p %l\n' | sed 's/ $//' | LC_ALL=C sort -k3
    find . \( -path ./dev -o -path ./proc -o -path ./sys -o -path ./opt/8auth -o -path ./var/log/apk.log \) -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum)
}
describe "$normal" > "$work/normal.txt"
describe "$kept/root" > "$work/ours.txt"
echo "=== normal install (<) and ours (>): $(grep -c . "$work/normal.txt") lines compared"
diff "$work/normal.txt" "$work/ours.txt" || true
echo "=== differences in the package database"
records() { awk 'BEGIN { RS = ""; FS = "\n" } { gsub(/\n/, "\t"); print }' "$(database_of "$1")" | LC_ALL=C sort; }
diff <(records "$normal") <(records "$kept/root") > "$work/records" && echo none || cut -c1-300 "$work/records"
echo "=== owners in the layer that aren't root's"
tar --numeric-owner -tvf "$kept/packages.tar" | awk '$2 != "0/0"'
echo "=== root adds a package to ours later"
cp -a "$kept/root" "$work/later"
inside "$work/later" /sbin/apk info | wc -l
inside "$work/later" /sbin/apk add --no-cache tree
inside "$work/later" /usr/bin/tree --version
inside "$work/later" /sbin/apk audit --system | head -20
