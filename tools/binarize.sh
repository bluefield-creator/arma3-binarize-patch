#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -ne 6 ]; then
  echo "usage: binarize.sh <exe> <workspace> <source dir> <output dir> <file> <log prefix>" >&2
  exit 2
fi

executable=$1
workspace=$2
source_dir=$3
output_dir=$4
file=$5
log_prefix=$6

mkdir -p "$(dirname "$log_prefix")"
cd "$workspace"
mkdir -p "${output_dir//\\//}"
WINEPREFIX="${BINARIZE_WINEPREFIX:-/tmp/opencode/wine-binarizer}" WINEDLLOVERRIDES="mscoree,mshtml=" WINEDEBUG=-all \
  /run/current-system/sw/bin/time -v -o "$log_prefix.time" \
  wine "$executable" -norecurse -always -silent -maxProcesses=0 \
  "$source_dir" "$output_dir" "$file" > "$log_prefix.log" 2>&1
grep -E 'Elapsed|Maximum resident' "$log_prefix.time"
