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
mmd -i "$out" ::/EFI ::/EFI/BOOT ::/EFI/systemd ::/EFI/cepheus ::/loader ::/loader/entries
mcopy -i "$out" "$systemdBoot" ::/EFI/BOOT/BOOTAA64.EFI
mcopy -i "$out" "$systemdBoot" ::/EFI/systemd/systemd-bootaa64.efi
mcopy -i "$out" "$kernel" ::/EFI/cepheus/Image
mcopy -i "$out" "$initrd" ::/EFI/cepheus/initrd
mcopy -i "$out" "$dtb" ::/EFI/cepheus/cepheus.dtb
mcopy -i "$out" "$loaderConf" ::/loader/loader.conf

# The tmpfs initrd mounts both / and the backing partition from its fstab.
case "$rootFsType" in
  ext4) rootArgs="root=PARTLABEL=$rootPartition rootfstype=ext4 rw " ;;
  tmpfs) rootArgs='' ;;
  *) echo "Unsupported root filesystem: $rootFsType" >&2; exit 1 ;;
esac
cat > nixos.conf <<EOF_ENTRY
title NixOS cepheus (original image)
devicetree /EFI/cepheus/cepheus.dtb
linux /EFI/cepheus/Image
initrd /EFI/cepheus/initrd
options init=$init $rootArgs$params
EOF_ENTRY
mcopy -i "$out" nixos.conf ::/loader/entries/
