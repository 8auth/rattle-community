#!/bin/sh
set -eu

database=$1
printf 'package\tversion\tlicence\tsource package\taports commit\tbuild recipe\n'
awk '
  /^[A-Za-z]:/ { field[substr($0, 1, 1)] = substr($0, 3) }
  /^$/ && field["P"] != "" {
    if (field["c"] !~ /^[0-9a-f]+$/ || length(field["c"]) != 40) { print "alpine-packages: no aports commit for " field["P"] > "/dev/stderr"; bad = 1 }
    printf "%s\t%s\t%s\t%s\t%s\t", field["P"], field["V"], field["L"], field["o"], field["c"]
    printf "https://gitlab.alpinelinux.org/alpine/aports/-/archive/%s/aports-%s.tar.gz (main/%s or community/%s)\n", field["c"], field["c"], field["o"], field["o"]
    split("", field)
  }
  END { exit bad }
' "$database"
