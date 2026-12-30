recipe=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
. "$recipe/recipe.conf"
work=$(mktemp -d)
set -E
trap 'echo "$0: line $LINENO: $BASH_COMMAND" >&2' ERR
trap 'kill $(jobs -p) 2> /dev/null || true; chmod -R u+w "$work"; rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/apks" "$work/base"

fetch() {
  curl -fsSL --retry 8 --retry-all-errors --connect-timeout 20 -o "$2" "$1"
}

unpack_crane() {
  fetch "$crane" "$work/crane.tar.gz"
  echo "$crane_sha256  $work/crane.tar.gz" | sha256sum -c --quiet -
  tar -xzf "$work/crane.tar.gz" -C "$work/bin" crane
  export PATH=$work/bin:$PATH
}

unpack_base() {
  crane export --platform linux/amd64 "$base@$base_digest" - | tar -xf - -C "$work/base" --no-same-owner --exclude='dev/*'
}

fetch_crates() {
  while read -r name number sum; do
    fetch "https://static.crates.io/crates/$name/$name-$number.crate" "$1/$name-$number.crate"
    echo "$sum  $1/$name-$number.crate" | sha256sum -c --quiet -
  done < "$recipe/crates.lock"
}

database_of() {
  find "$1" -path '*/apk/db/installed' -type f
}

apk() {
  "$work/bin/apk.static" "$@"
}
