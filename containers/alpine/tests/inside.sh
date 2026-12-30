#!/bin/bash
set -uo pipefail

tests=$(cd "$(dirname "$0")" && pwd)
kind=$1
. "$tests/../recipe.conf"
if [ "${2:-}" != offline ]; then
  (exec 3<> /dev/tcp/1.1.1.1/443) 2> /dev/null && echo "before: this container can connect" || echo "before: this container can't connect either, so the filter shows nothing new"
  if [ "$kind" = alpine ]; then
    git ls-remote https://github.com/8auth/rattle-community HEAD | grep -q HEAD || { echo "FAILED: git doesn't read a repository over https"; exit 1; }
    echo "ok: git reads a repository over https, before the network is off"
  fi
  exec python3 "$tests/offline.py" bash "$0" "$kind" offline
fi

failed=0
ok() { echo "ok: $1"; }
bad() { echo "FAILED: $1"; [ ! -f "$log" ] || tail -40 "$log"; failed=1; }
log=$(mktemp)
passes() { name=$1; shift; if "$@" > "$log" 2>&1; then ok "$name"; else bad "$name"; fi; }
refuses() { name=$1 wanted=$2; shift 2; "$@" > "$log" 2>&1; code=$?; if [ $code = "$wanted" ]; then ok "$name (exit $code)"; else bad "$name: exit $code, not $wanted"; fi; }
says() { if grep -qF -- "$1" "$log"; then ok "it says: $1"; else bad "it doesn't say: $1"; fi; }

refuses "bash can't connect" 1 bash -c 'exec 3<> /dev/tcp/1.1.1.1/443'
refuses "a grandchild can't connect" 1 sh -c "python3 -c 'import socket; socket.create_connection((\"1.1.1.1\", 443), 5)'"
says "Network"
[ "$(id -u)" != 0 ] && ok "user $(id -u), without root rights" || bad "this runs as root"

passes "rattle starts" rattle --version; says "rattle $release (commit $commit, target x86_64-linux)"
passes "cargo-rattle starts" cargo-rattle --version; says "$release+$(echo "$commit" | cut -c1-12)"
passes "antt starts" antt --version; says "$release+$(echo "$commit" | cut -c1-12)"
sha256sum /opt/rattle/rattle /opt/rattle/cargo-rattle /opt/rattle/antt

cd "$(mktemp -d)"
passes "a new project" cargo-rattle new --no-agents hello
cd hello
passes "it builds and runs" cargo-rattle run; says "Hello, Rattle! Twice 21 is 42."
passes "its tests pass" cargo-rattle test; says "1 passed; 0 failed"
passes "it proves" cargo-rattle prove; says 'Proved `hello`'
passes "the proved program runs" target/prove/bin/hello; says "Twice 21 is 42."
sed -i 's/^fn double(x: u8) -> u8$/fn  double( x:u8 )->u8/' src/main.rt
refuses "the formatter finds a badly laid out file" 1 cargo-rattle fmt --check
passes "the formatter mends it" cargo-rattle fmt
passes "and finds nothing more" cargo-rattle fmt --check
grep -qx 'fn double(x: u8) -> u8' src/main.rt && ok "the line is as it was" || bad "the line isn't as it was"
sed -i 's/ensures { result ≡ x + x }/ensures { result ≡ x + x + 1 }/' src/main.rt
refuses "a false contract is refused" 101 cargo-rattle prove
if grep -F 'Proved `hello`' "$log"; then bad "it says Proved"; fi
sed -i 's/ensures { result ≡ x + x + 1 }/ensures { result ≡ x + x }/; s/^    x + x$/    x + 1/' src/main.rt
refuses "one changed line of code is refused" 101 cargo-rattle prove
if grep -F 'Proved `hello`' "$log"; then bad "it says Proved"; fi

cd "$(mktemp -d)"
cargo-rattle new --no-agents example > /dev/null 2>&1
sed '/^fn main/i #[unconfined]' "/opt/rattle/$example" > example/src/main.rt
cd example
passes "upstream's $example proves" cargo-rattle prove; says 'Proved `example`'

without=$(mktemp -d)
cp -r /opt/rattle/. "$without" && rm "$without/antt" "$without/antt-core"
passes "cargo-rattle prove needs no antt: it proves where there is none" env "PATH=$without:/usr/local/bin:/usr/bin:/bin" "RATTLE_COMPILER=$without" cargo-rattle prove; says 'Proved `example`'
rm -r "$without"

project=$(mktemp -d /tmp/antt.XXXXXX)
mkdir "$project/src"
echo '{"name": "small", "mounts": {"std": "../../opt/rattle/lib"}}' > "$project/antt-project.json"
cp "$tests/Lib.antt" "$project/src/Lib.antt"
cd "$project"
passes "an AnTT project checks" antt check .; says "0 not"
passes "antt type" antt type src/Lib.antt join_none; says "≡"
passes "antt info" antt info src/Lib.antt; head -5 "$log"
passes "antt fmt" antt fmt src/Lib.antt
cp src/Lib.antt laid-out
sed -i 's/^join none b = b$/join   none b   =  b/' src/Lib.antt
refuses "antt fmt --check finds a badly laid out file" 1 antt fmt --check src/Lib.antt
passes "antt fmt mends it" antt fmt src/Lib.antt
cmp src/Lib.antt laid-out && ok "the file is as it was" || bad "the file isn't as it was"
sed -i 's/= ap more (join_none a)$/= join_none a/' src/Lib.antt
refuses "a false AnTT proof is refused" 1 antt check .; says "TypeMismatch"
grep -rhao -m1 'antt-checked-[^ ]*bid-[0-9a-f]*' "${ANTT_CACHE_DIR:-$HOME/.cache/antt}" 2> /dev/null | sort -u | head -3
cp -r /opt/rattle/lib library
passes "antt checks its whole library from nothing" antt check --no-cache -j 4 library/src; says "85 module(s), 2178 declaration(s) admitted, 0 not"

if [ "$kind" = alpine ]; then
  passes "every file of the release is as it was released" sh -c 'cd /opt/rattle && sha256sum -c SHA256SUMS'
  grep -cE '^(LICENSE|NOTICE): OK|^\./(LICENSE|NOTICE): OK' "$log" | grep -qx 2 && ok "LICENSE and NOTICE too" || bad "LICENSE or NOTICE isn't in SHA256SUMS"
  cd "$(mktemp -d)"
  cargo-rattle new --no-agents calls-c > /dev/null 2>&1
  cd calls-c
  printf 'unsafe extern "C" {\n    fn getpid() -> i32;\n    fn abs(n: i32) -> i32;\n}\n\nfn main() {\n    println!("{} {}", unsafe { getpid() } > 0, unsafe { abs(-42) });\n}\n' > src/main.rt
  passes "a Rattle program that calls C builds" cargo-rattle build
  passes "and runs" target/debug/calls_c; says "true 42"
  printf 'int twice(int n) { return 2 * n; }\n' > twice.c
  passes "a static library" sh -c 'cc -c twice.c && ar rcs libtwice.a twice.o && strip --strip-debug libtwice.a'
  mkdir bin && printf '#!/bin/sh\nexec /usr/bin/cc "$@" %s\n' "$PWD/libtwice.a" > bin/cc && chmod +x bin/cc
  cp target/debug/calls_c calls-libc
  sed -i 's/fn abs(n: i32) -> i32;/fn twice(n: i32) -> i32;/; s/getpid() } > 0, unsafe { abs(-42)/getpid() } > 0, unsafe { twice(21)/' src/main.rt
  passes "a Rattle program that calls a static library links" env "PATH=$PWD/bin:$PATH" cargo-rattle build
  passes "and runs, too" target/debug/calls_c; says "true 42"
  passes "gdb runs it" gdb --batch -ex run target/debug/calls_c; says "exited normally"
  printf '#include <stdio.h>\nint main(void) { puts("C works"); return 0; }\n' > c.c
  printf 'c: c.c\n\tcc -o c c.c\n' > Makefile
  passes "make and the C compiler" make; passes "a C program" ./c; says "C works"
  passes "git" sh -c 'git init -q . && git add src && git -c user.name=t -c user.email=t@example.invalid commit -qm t && git log --oneline'
  passes "apk info" apk info -v; for package in $(cat "$tests/../packages.txt"); do apk info -e "$package" > /dev/null || bad "apk doesn't know $package"; done
  sed 's,/proc/cpuinfo,cpuinfo,' /opt/8auth/enter.sh > enter.sh
  echo 'flags : fpu sse2 avx' > cpuinfo
  refuses "a processor without AVX2 is refused" 69 sh enter.sh true; says "AVX2"
  passes "this processor is taken" sh /opt/8auth/enter.sh true
  for file in LICENSE NOTICE licenses/rust-crates/README.md licenses/antt-crates/README.md; do [ -s "/opt/rattle/$file" ] || bad "no $file"; done
  python3 -c 'import json; print("ok: the SBOM names", len(json.load(open("/opt/8auth/sbom.spdx.json"))["packages"]), "parts")' || bad "the SBOM isn't JSON"
  python3 - <<'PY' || bad "the SBOM misses crates"
import json, re
named = {(part["name"], part["versionInfo"]) for part in json.load(open("/opt/8auth/sbom.spdx.json"))["packages"]}
crates = {found for page in ("rust-crates", "antt-crates") for found in re.findall(r"^\| ([a-z0-9_-]+) \| ([0-9][^ ]*) \|", open(f"/opt/rattle/licenses/{page}/README.md").read(), re.M)}
assert ("mimalloc", "0.1.52") in crates and not crates - named, crates - named
print("ok: the SBOM names all", len(crates), "crates that the release lists for rattle and antt")
PY
  [ "$(tail -n +2 /opt/8auth/packages.tsv | wc -l)" = "$(apk info 2> /dev/null | wc -l)" ] && ok "every package is in packages.tsv" || bad "packages.tsv misses packages"
  passes "nobody can write into /opt/rattle" sh -c '! touch /opt/rattle/x'
fi
killed=$(awk '$1 == "oom_kill" { print $2 }' /sys/fs/cgroup/memory.events)
[ "$killed" = 0 ] && ok "no process was killed for memory, peak $(cat /sys/fs/cgroup/memory.peak)" || bad "$killed processes were killed for memory"
[ $failed = 0 ] && echo "ALL PASSED: $kind" || echo "SOMETHING FAILED: $kind"
exit $failed
