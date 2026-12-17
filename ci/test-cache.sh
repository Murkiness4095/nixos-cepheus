#!/usr/bin/env bash
# Exercise the same export/import path as Actions without publishing anything.
set -euo pipefail
script=$(realpath "$(dirname "$0")/cache.sh")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export RUNNER_TEMP="$work" GITHUB_STEP_SUMMARY="$work/summary"
mkdir source
printf 'test kernel\n' > source/kernel
kernel=$(nix-store --add source/kernel)
printf '%s\n' "$kernel" > source/modules
modules=$(nix-store --add source/modules)
jq -n --arg kernel "$kernel" --arg modules "$modules" '
  {kernel: {path: $kernel, target: $kernel}, kernelModules: {path: $modules, target: $modules}}
' > cepheus-plan.json
bash "$script" key kernel | grep '^key=cepheus-'
bash "$script" build kernel
rm result-kernel result-kernelModules
nix-store --store "$work/clean" --import < cepheus-kernel.export > /dev/null
cmp source/kernel "$work/clean$kernel"
cmp source/modules "$work/clean$modules"
bash "$script" restore kernel
cmp source/kernel result-kernel
cmp source/modules result-kernelModules
