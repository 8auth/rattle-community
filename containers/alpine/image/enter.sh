#!/bin/sh
if ! grep -m1 '^flags' /proc/cpuinfo | grep -qw avx2; then
  echo "rattle: this image needs an x86-64 processor with AVX2, such as Intel Haswell, AMD Zen or newer." >&2
  echo "The processor here, or the emulator that stands in for one, doesn't have it, so I stop before anything starts." >&2
  exit 69
fi
exec "$@"
