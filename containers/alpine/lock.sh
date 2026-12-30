#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/tools.sh"

unpack_crane
unpack_base
for repository in main community; do
  curl -fsS "$packages/$repository/x86_64/" | grep -oE '"[^"/]+\.apk"' | tr -d '"' | sed "s/%2B/+/g; s/^/$repository /" >> "$work/listed"
done
lock() {
  grep -m1 -E " $2$" "$work/listed" | while read -r repository file; do
    fetch "$packages/$repository/x86_64/$file" "$work/apks/$file"
    echo "$1 $repository $file $(sha256sum "$work/apks/$file" | cut -d' ' -f1)"
  done
}
escape() { sed 's/[.+]/\\&/g'; }
{
  for tool in apk-tools-static spdx-licenses-text proot-static; do lock tool "$tool-[0-9][^ ]*\.apk"; done
  tar -xzf "$work"/apks/apk-tools-static-*.apk -C "$work/bin" --strip-components=1 sbin/apk.static 2> /dev/null
  sed -n 's/^P://p' "$(database_of "$work/base")" | cat - "$recipe/packages.txt" | xargs "$work/bin/apk.static" --root "$work/base" --no-cache --simulate add --upgrade > "$work/plan" || { cat "$work/plan" >&2; exit 1; }
  sed -nE 's/^\([ 0-9/]+\) (Installing|Upgrading) ([^ ]+) \((.* -> )?([^)]+)\).*/\2-\4.apk/p' "$work/plan" | while read -r file; do
    lock image "$(echo "$file" | escape)"
  done
} > "$work/lock"
cat "$work/plan" >&2
cat "$work/lock"
