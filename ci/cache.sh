#!/usr/bin/env bash
set -euo pipefail

plan="${RUNNER_TEMP:?}/cepheus-plan.json"
case "$2" in
  kernel) stages=(kernel kernelModules) ;;
  initrd) stages=(modulesClosure initialRamdisk) ;;
  system) stages=(toplevel) ;;
  images) stages=(esp rootfs) ;;
  denial) stages=(denial) ;;
  *) exit 2 ;;
esac

paths=()
targets=()
for stage in "${stages[@]}"; do
  paths+=("$(jq -er --arg k "$stage" '.[$k].path' "$plan")")
  targets+=("$(jq -er --arg k "$stage" '.[$k].target' "$plan")")
done

archive="$RUNNER_TEMP/cepheus-$2.export"
case "$1:$2" in
  build:images|build:denial)
    nix build --no-link -L "${targets[@]}"
    ;;
  *:images|*:denial) exit 2 ;;
  key:*)
    digest=$(printf '%s\n' "${paths[@]}" | sha256sum)
    echo "key=cepheus-v1-aarch64-$2-${digest%% *}"
    exit 0
    ;;
  restore:*)
    nix-store --import < "$archive" > /dev/null
    nix build --no-link --max-jobs 0 "${targets[@]}"
    ;;
  build:*)
    nix build --no-link -L "${targets[@]}"
    # Actions compresses the export. Include runtime references for a fresh runner.
    nix-store --query --requisites "${paths[@]}" > "$archive.paths"
    mapfile -t closure < "$archive.paths"
    nix-store --export "${closure[@]}" > "$archive"
    ;;
  *) exit 2 ;;
esac
for i in "${!stages[@]}"; do
  test -e "${paths[i]}"
  ln -s "${paths[i]}" "result-${stages[i]}"
  echo "- ${stages[i]} ($1) — \`${paths[i]}\`" >> "$GITHUB_STEP_SUMMARY"
done
