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
# Match the Mi 9 UFS logical sector size. One sector per FAT32 cluster.
mkfs.vfat -F 32 -S 4096 -s 1 -n CEPHEUS-ESP "$out"
mmd -i "$out" ::/EFI ::/EFI/BOOT ::/EFI/systemd ::/EFI/nixos ::/loader ::/loader/entries
mcopy -i "$out" "$systemdBoot" ::/EFI/BOOT/BOOTAA64.EFI
mcopy -i "$out" "$systemdBoot" ::/EFI/systemd/systemd-bootaa64.efi
mcopy -i "$out" "$kernel" ::/EFI/nixos/Image
mcopy -i "$out" "$initrd" ::/EFI/nixos/initrd
mcopy -i "$out" "$dtb" ::/EFI/nixos/cepheus.dtb
mcopy -i "$out" "$loaderConf" ::/loader/loader.conf

cat > nixos.conf <<EOF_ENTRY
title NixOS cepheus (kernel DTB)
devicetree /EFI/nixos/cepheus.dtb
linux /EFI/nixos/Image
initrd /EFI/nixos/initrd
options init=$init root=PARTLABEL=$rootPartition rootfstype=ext4 rw $params
EOF_ENTRY
mcopy -i "$out" nixos.conf ::/loader/entries/
