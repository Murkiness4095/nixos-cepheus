#!/usr/bin/env bash
# Exercise the packer with a temporary FAT filesystem and fixture files only.
set -euo pipefail
packer=$(realpath "$(dirname "$0")/../modules/cepheus/make-esp.sh")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export bootspec=boot.json out=test.img espSize=64M rootPartition=test-root
export loaderConf=loader.conf systemdBoot=boot.efi
printf 'default nixos.conf\n' > loader.conf
for file in boot.efi Image initrd board.dtb; do echo "$file" > "$file"; done
cat > boot.json <<'JSON'
{
  "org.nixos.bootspec.v1": {
    "kernel": "Image", "initrd": "initrd", "init": "/test/init",
    "kernelParams": ["console=tty0", "rootwait"]
  },
  "org.nixos.systemd-boot": { "devicetree": "board.dtb" }
}
JSON
bash "$packer"
mtype -i "$out" ::/loader/entries/nixos.conf > primary
mtype -i "$out" ::/loader/entries/nixos-uefi.conf > fallback
grep -Fx 'devicetree /EFI/nixos/cepheus.dtb' primary
if grep -q '^devicetree ' fallback; then exit 1; fi
for entry in primary fallback; do
  grep -Fx 'options init=/test/init root=PARTLABEL=test-root rootfstype=ext4 rw console=tty0 rootwait' "$entry"
done
mtype -i "$out" ::/EFI/nixos/cepheus.dtb | cmp - board.dtb
mtype -i "$out" ::/EFI/BOOT/BOOTAA64.EFI | cmp - boot.efi
printf '{}\n' > boot.json
if bash "$packer"; then exit 1; fi
