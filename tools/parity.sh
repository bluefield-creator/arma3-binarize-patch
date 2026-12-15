#!/usr/bin/env bash
set -uo pipefail

if [ "$#" -lt 4 ]; then
  echo "usage: parity.sh <exe> <label> <workspace> <log dir> [source dir and file pairs as dir/file.p3d...]" >&2
  exit 2
fi

executable=$1
label=$2
workspace=$3
log_dir=$4
shift 4
tools_dir=$(cd "$(dirname "$0")" && pwd)

for model in "$@"; do
  directory=$(dirname "$model")
  file=$(basename "$model")
  source_dir="${directory//\//\\}\\"
  output_dir="out_${label}\\${directory//\//\\}"
  log_prefix="$log_dir/${label}_${directory//\//_}_${file%.p3d}"
  start=$(date +%s%N)
  "$tools_dir/binarize.sh" "$executable" "$workspace" "$source_dir" "$output_dir" "$file" "$log_prefix" > /dev/null
  status=$?
  end=$(date +%s%N)
  elapsed_ms=$(( (end - start) / 1000000 ))
  output="$workspace/out_${label}/$directory/$file"
  if [ -f "$output" ]; then
    hash=$(sha256sum "$output" | cut -c1-16)
  else
    hash=missing
  fi
  printf '%s %s %d.%03d %s %s\n' "$label" "$model" $((elapsed_ms / 1000)) $((elapsed_ms % 1000)) "$status" "$hash"
done
