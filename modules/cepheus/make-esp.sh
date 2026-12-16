# Inputs are passed by the Nix derivation.
: "${bootspec:?}" "${espSize:?}" "${out:?}" "${systemdBoot:?}" "${loaderConf:?}" "${rootPartition:?}"
set -euo pipefail

spec=$(jq -ce '."org.nixos.bootspec.v1"' "$bootspec")
kernel=$(jq -er '.kernel' <<< "$spec")
initrd=$(jq -er '.initrd' <<< "$spec")
init=$(jq -er '.init' <<< "$spec")
params=$(jq -er '.kernelParams | join(" ")' <<< "$spec")
dtb=$(jq -er '."org.nixos.systemd-boot".devicetree' "$bootspec")

truncate -s "$espSize" "$out"
mkfs.vfat -F 32 -n CEPHEUS-ESP "$out"
mmd -i "$out" ::/EFI ::/EFI/BOOT ::/EFI/systemd ::/EFI/nixos ::/loader ::/loader/entries
mcopy -i "$out" "$systemdBoot" ::/EFI/BOOT/BOOTAA64.EFI
mcopy -i "$out" "$systemdBoot" ::/EFI/systemd/systemd-bootaa64.efi
mcopy -i "$out" "$kernel" ::/EFI/nixos/Image
mcopy -i "$out" "$initrd" ::/EFI/nixos/initrd
mcopy -i "$out" "$dtb" ::/EFI/nixos/cepheus.dtb
mcopy -i "$out" "$loaderConf" ::/loader/loader.conf

cat > common <<EOF_ENTRY
linux /EFI/nixos/Image
initrd /EFI/nixos/initrd
options init=$init root=PARTLABEL=$rootPartition rootfstype=ext4 rw $params
EOF_ENTRY
{
  echo 'title NixOS cepheus (kernel DTB)'
  echo 'devicetree /EFI/nixos/cepheus.dtb'
  cat common
} > nixos.conf
{
  echo 'title NixOS cepheus (UEFI DTB)'
  cat common
} > nixos-uefi.conf
mcopy -i "$out" nixos.conf nixos-uefi.conf ::/loader/entries/
