#!/bin/sh
set -eu

installed=$1 texts=$2 out=$3
mkdir -p "$out"
sed -nE '/^unzip-[0-9]/s/\(custom\)/(Info-ZIP)/; s/Public[ -]Domain/OR/g; s/^.* \{[^}]*\} \((.*)\) \[installed\]$/\1/p' "$installed" | tr '() ' '\n' | grep -vxE 'AND|OR|WITH|' | sort -u > "$out/names"
missing=
while read -r name; do
  if [ -f "$texts/$name.txt" ]; then
    cp "$texts/$name.txt" "$out/$name.txt"
  elif [ -f "$texts/deprecated_$name.txt" ]; then
    cp "$texts/deprecated_$name.txt" "$out/$name.txt"
  else
    missing="$missing $name"
  fi
done < "$out/names"
rm "$out/names"
[ -z "$missing" ] || { echo "alpine-licences: SPDX has no text for$missing" >&2; exit 1; }
