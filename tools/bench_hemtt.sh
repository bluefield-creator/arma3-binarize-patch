#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 3 ]; then
  echo "usage: bench_hemtt.sh <label> <mod dir> <log dir> (HEMTT and HEMTT_BI_TOOLS pick the binaries)" >&2
  exit 2
fi

label=$1
mod_dir=$2
log_dir=$3
mkdir -p "$log_dir/$label"

cd "$mod_dir"
flock -w 1800 /tmp/kgd-heavy.lock \
  /run/current-system/sw/bin/time -v -o "$log_dir/$label/hemtt.time" \
  env WINEDLLOVERRIDES="mscoree,mshtml=" WINEDEBUG=-all "${HEMTT:-hemtt}" build -v \
  > "$log_dir/$label/hemtt.log" 2>&1
cp .hemttout/build/addons/*.pbo "$log_dir/$label/"
sha256sum "$log_dir/$label/"*.pbo
grep -E 'Elapsed|Maximum resident' "$log_dir/$label/hemtt.time"
