#!/bin/sh
set -eu

image=$1 installed=$2 pins=$3
shift 3
created=$(date -u -d "@${SOURCE_DATE_EPOCH:-0}" +%Y-%m-%dT%H:%M:%SZ)
{
  sed -nE 's/^(.*)-([0-9][^ ]*-r[0-9]+) [^ ]+ \{[^}]*\} \((.*)\) \[installed\]$/apk\t\1\t\2\t\3/p' "$installed"
  sed -nE 's/^\| ([a-z0-9_-]+) \| ([0-9][^ ]*) \| (.*) \|$/cargo\t\1\t\2\t\3/p' "$@"
  sed -E 's/ *\| */\t/g; s/^/generic\t/' "$pins"
} | LC_ALL=C sort -u | awk -F '\t' -v image="$image" -v created="$created" '
  function quoted(text) { gsub(/["\\]/, "\\\\&", text); return "\"" text "\"" }
  BEGIN {
    printf "{\"spdxVersion\":\"SPDX-2.3\",\"dataLicense\":\"CC0-1.0\",\"SPDXID\":\"SPDXRef-DOCUMENT\",\"name\":%s,", quoted(image)
    printf "\"documentNamespace\":%s,", quoted("https://8auth.com/spdx/" image)
    printf "\"creationInfo\":{\"created\":%s,\"creators\":[\"Organization: 8auth\"]},\"packages\":[", quoted(created)
  }
  {
    printf "%s\n{\"SPDXID\":\"SPDXRef-%d\",\"name\":%s,\"versionInfo\":%s,\"downloadLocation\":\"NOASSERTION\",\"filesAnalyzed\":false,", (NR > 1 ? "," : ""), NR, quoted($2), quoted($3)
    printf "\"licenseConcluded\":\"NOASSERTION\",\"licenseDeclared\":\"NOASSERTION\",\"licenseComments\":%s,", quoted($4)
    printf "\"externalRefs\":[{\"referenceCategory\":\"PACKAGE-MANAGER\",\"referenceType\":\"purl\",\"referenceLocator\":%s}]}", quoted("pkg:" ($1 == "apk" ? "apk/alpine" : $1) "/" $2 "@" $3)
    related = related sprintf(",\n{\"spdxElementId\":\"SPDXRef-DOCUMENT\",\"relationshipType\":\"DESCRIBES\",\"relatedSpdxElement\":\"SPDXRef-%d\"}", NR)
  }
  END { printf "],\"relationships\":[%s]}\n", substr(related, 2) }
'
