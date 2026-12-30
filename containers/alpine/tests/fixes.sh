#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/../tools.sh"
listed=$(realpath "$1")

while read -r role repository file sum; do
  case $file in apk-tools-static-*) fetch "$packages/$repository/x86_64/$file" "$work/apks/$file" ;; *) continue ;; esac
  echo "$sum  $work/apks/$file" | sha256sum -c --quiet -
done < "$recipe/packages.lock"
tar -xzf "$work"/apks/apk-tools-static-*.apk -C "$work/bin" --strip-components=1 sbin/apk.static 2> /dev/null
for repository in main community; do
  fetch "https://secdb.alpinelinux.org/$branch/$repository.json" "$work/$repository.json"
  fetch "$packages/$repository/x86_64/" "$work/$repository.html"
done
python3 - "$listed" "$work"/{main,community}.json > "$work/pairs" <<'PY'
import csv, json, sys
ours = {row["source package"]: row["version"] for row in csv.DictReader(open(sys.argv[1]), delimiter="\t")}
for database in sys.argv[2:]:
    for entry in json.load(open(database))["packages"]:
        name = entry["pkg"]["name"]
        for version, problems in entry["pkg"]["secfixes"].items():
            if name in ours and version != "0":
                print(name, ours[name], version, ",".join(problems).replace(" ", ","))
PY
failed=0
while read -r name have fixed problems; do
  [ "$("$work/bin/apk.static" version -t "$have" "$fixed")" != "<" ] || { echo "FAILED: $name $have, and $fixed fixes $problems"; failed=1; }
done < "$work/pairs"
[ -s "$work/pairs" ] && [ $failed = 0 ] && echo "ok: Alpine's list names no fix in $branch that these packages lack, $(wc -l < "$work/pairs") entries compared"
newer=0
while IFS=$'\t' read -r name have _; do
  grep -qF "\"$name-$have.apk\"" <(sed 's/%2B/+/g' "$work"/*.html) || { echo "not the newest in $branch: $name $have"; newer=$((newer + 1)); }
done < <(tail -n +2 "$listed")
echo "packages with a newer build in $branch: $newer"
exit $failed
