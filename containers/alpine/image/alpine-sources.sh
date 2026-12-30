#!/bin/bash
set -euo pipefail

branch=$1 out=$2
shift 2
mkdir -p "$out"
tail -qn +2 "$@" | cut -f 4,5 | sort -u | while read -r origin commit; do
  place=$out/$origin-$commit
  [ ! -d "$place" ] || continue
  work=$(mktemp -d)
  for repository in main community; do
    curl -fsSL --retry 8 --retry-all-errors --connect-timeout 20 -o "$work/recipe.tar.gz" "https://gitlab.alpinelinux.org/alpine/aports/-/archive/$commit/aports-$commit.tar.gz?path=$repository/$origin" 2> "$work/error" && break
    rm -f "$work/recipe.tar.gz"
  done
  [ -f "$work/recipe.tar.gz" ] || { echo "alpine-sources: no recipe for $origin at $commit" >&2; cat "$work/error" >&2; exit 1; }
  mkdir "$work/recipe"
  tar -xzf "$work/recipe.tar.gz" -C "$work/recipe" --strip-components=3
  (
    cd "$work/recipe"
    set +eu
    CARCH=x86_64 CHOST=x86_64-alpine-linux-musl CBUILD=x86_64-alpine-linux-musl CTARGET=x86_64-alpine-linux-musl startdir=$PWD srcdir=$PWD
    . ./APKBUILD
    printf '%s\n' "$sha512sums" | sed '/^$/d' > "$work/sums"
  ) < /dev/null
  while read -r sum name; do
    [ -f "$work/recipe/$name" ] || curl -fsSL --retry 8 --retry-all-errors --connect-timeout 20 -o "$work/recipe/$name" "https://distfiles.alpinelinux.org/distfiles/$branch/$name"
    echo "$sum  $work/recipe/$name" | sha512sum -c --quiet -
  done < "$work/sums"
  mv "$work/recipe" "$place"
  echo "$origin $commit: $(wc -l < "$work/sums") files, $(du -sh "$place" | cut -f 1)"
done
