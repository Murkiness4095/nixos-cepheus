#!/usr/bin/env bash
# Old hand-written entries share EFI/nixos with systemd-boot's garbage collector.
set -euo pipefail
mode=${1:?expected check or migrate}
[[ $mode == check || $mode == migrate ]] || exit 2
cd "${2:?expected ESP mount point}"
[[ -d loader/entries ]] || exit 0
shopt -s nullglob
tmp=
trap 'if [[ -n $tmp ]]; then rm -f -- "$tmp"; fi' EXIT
for entry in loader/entries/*.conf; do
  # nixos-*.conf belongs to the installer. The old nixos-uefi.conf is unsafe.
  [[ $entry == loader/entries/nixos-*.conf ]] && continue
  files=()
  while read -r key path rest || [[ -n $key ]]; do
    case $key in linux|initrd|devicetree) ;; *) continue ;; esac
    [[ $path == /EFI/nixos/* ]] || continue
    if [[ $mode == check ]]; then
      echo "$entry references $path. Migrate legacy ESP entries before rebuilding (docs/boot.md)." >&2
      exit 1
    fi
    [[ $path =~ ^/EFI/nixos/[[:alnum:]_][[:alnum:]_.-]*$ && -z $rest && -s .$path ]] || {
      echo "Invalid or missing boot file in $entry: $path" >&2
      exit 1
    }
    files+=("${path##*/}")
  done < "$entry"
  ((${#files[@]})) || continue
  mkdir -p EFI/cepheus-legacy
  for name in "${files[@]}"; do
    src=EFI/nixos/$name
    dst=EFI/cepheus-legacy/$name
    if [[ ! -e $dst ]]; then
      tmp=$(mktemp "$dst.XXXXXX")
      cp "$src" "$tmp"
      cmp "$src" "$tmp"
      mv -T -n "$tmp" "$dst"
      rm -f -- "$tmp"
      tmp=
    fi
    cmp "$src" "$dst"
  done
  # Publish the entry only after its payloads are durable. Keep originals intact.
  tmp=$(mktemp "$entry.XXXXXX")
  sed -E 's@^([[:space:]]*(linux|initrd|devicetree)[[:space:]]+)/EFI/nixos/@\1/EFI/cepheus-legacy/@' "$entry" > "$tmp"
  sync -f .
  mv "$tmp" "$entry"
  tmp=
  sync -f .
done
