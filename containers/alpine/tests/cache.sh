#!/bin/bash
set -euo pipefail
tests=$(cd "$(dirname "$0")" && pwd)
own=$1 others=$2
project=$(mktemp -d /tmp/antt.XXXXXX)
mkdir "$project/src"
printf '{"name": "small", "mounts": {"std": "../../opt/rattle/lib"}}\n' > "$project/antt-project.json"
cp "$tests/Lib.antt" "$project/src/Lib.antt"
cd "$project"
keys() { grep -rhao -m1 'antt-checked-[^ "]*bid-[0-9a-f]*' "$1" | sort | uniq -c; }
sums() { (cd "$1" && find . -name '*.oantt' | LC_ALL=C sort | xargs sha256sum); }

mkdir -p "$own"
ANTT_CACHE_DIR=$own antt check . | tail -3
echo "made here:"; keys "$own"
sums "$own" > before
ANTT_CACHE_DIR=$own antt check . | tail -1
sums "$own" | cmp - before && echo "ok: a second run takes its own cache and leaves the files as they are"
ANTT_CACHE_DIR=$own antt report src/Lib.antt | grep -m1 kernel_build
[ -d "$others" ] || exit 0
cp -r "$others" borrowed && chmod -R u+w borrowed
echo "=== made in the other image:"; keys borrowed
[ "$(keys borrowed | awk '{ print $2 }')" != "$(keys "$own" | awk '{ print $2 }')" ] && echo "ok: it has another key"
sums borrowed > before
ANTT_CACHE_DIR=$PWD/borrowed antt check . > said
tail -3 said
if grep -qE "cache|unchanged" said; then echo "FAILED: it took something from the other image"; exit 1; fi
echo "after a run here:"; keys borrowed
sums borrowed > after
same=$(comm -12 <(sort before) <(sort after) | wc -l)
[ "$same" = 0 ] && echo "ok: every one of the $(wc -l < before) files was checked again and replaced" || { echo "FAILED: $same files of the other image were left"; exit 1; }
