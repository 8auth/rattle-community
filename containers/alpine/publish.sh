#!/bin/bash
set -euo pipefail
. "$(dirname "$0")/tools.sh"

tag=$1
address=ghcr.io/8auth/rattle
refuse() { echo "publish: $1" >&2; exit 1; }
[ "$tag" = "$version" ] || refuse "the recipe is about $version and not about $tag"
. "$recipe/tested.lock"
[ "$tested_version" = "$tag" ] || refuse "tested.lock is about '$tested_version'"
for digest in "$tested_image" "$tested_sources"; do
  echo "$digest" | grep -Eqx 'sha256:[0-9a-f]{64}' || refuse "tested.lock records no digest"
done
: "${TESTED_AT:?names the registry that has the tested images}"

IFS= read -r token || [ -n "$token" ] || refuse "there's no token on stdin"
[[ $token =~ ^[A-Za-z0-9_]+$ ]] || refuse "what came on stdin isn't a token"
printf 'header = "Authorization: Bearer %s"\n' "$token" | curl -fsS --config - -D "$work/answer" -o /dev/null https://api.github.com/user || refuse "GitHub doesn't take this token"
scopes=$(tr -d '\r' < "$work/answer" | sed -n 's/^x-oauth-scopes: *//Ip')
[[ ",${scopes// /}," == *,write:packages,* ]] || refuse "the token lacks write:packages, it has: ${scopes:-no scopes}"

unpack_crane
export DOCKER_CONFIG=$work/docker
printf '%s' "$token" | crane auth login ghcr.io --username spdrman --password-stdin
token=
there() {
  if found=$(crane digest "$address:$1" 2>&1); then echo "$found" | tail -1; return; fi
  for word in MANIFEST_UNKNOWN NAME_UNKNOWN; do
    if grep -qF "GET https://${address/\//\/v2\/}/manifests/$1: $word: " <<< "$found"; then echo none; return; fi
  done
  refuse "I can't tell if $address:$1 is there: $found"
}
image_there=$(there "$tag")
sources_there=$(there "$tag-sources")
[ "$image_there" = none ] || refuse "$address:$tag is there already, as $image_there, and a tag is never pushed twice"
[ "$sources_there" = none ] || [ "$sources_there" = "$tested_sources" ] || refuse "$address:$tag-sources is there already, as $sources_there, and those aren't the tested sources"
[ "$(crane digest "$TESTED_AT:$tag-sources")" = "$tested_sources" ] || refuse "$TESTED_AT:$tag-sources isn't the tested one"
[ "$(crane digest "$TESTED_AT:$tag")" = "$tested_image" ] || refuse "$TESTED_AT:$tag isn't the tested one"
for digest in "$tested_sources" "$tested_image"; do
  crane validate --remote "$TESTED_AT@$digest" || refuse "$TESTED_AT@$digest is damaged"
done
echo "every check passed, now it goes out"
if [ "$sources_there" = none ]; then
  crane copy "$TESTED_AT@$tested_sources" "$address:$tag-sources"
else
  echo "the tested sources are there already, so I don't send them again"
fi
crane copy "$TESTED_AT@$tested_image" "$address:$tag"
[ "$(crane digest "$address:$tag-sources")" = "$tested_sources" ] || refuse "the sources have another digest than the tested ones"
[ "$(crane digest "$address:$tag")" = "$tested_image" ] || refuse "the image has another digest than the tested one"
echo "published $address:$tag@$tested_image"
