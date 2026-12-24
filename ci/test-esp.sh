#!/usr/bin/env bash
# Exercise the packer and migration with temporary fixture files only.
set -euo pipefail
packer=$(realpath "$(dirname "$0")/../modules/cepheus/make-esp.sh")
legacy=${1:?expected the packaged ESP migration executable}
run_legacy() {
  env -i PATH= "$legacy" "$@"
}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
export bootspec=boot.json out=test.img espSize=512M rootPartition=test-root
export loaderConf=loader.conf systemdBoot=boot.efi rootFsType=ext4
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
# FAT BPB offsets 11..13: bytes per sector (little endian), sectors per cluster.
test "$(od -An -tx1 -j11 -N3 "$out" | tr -d ' ')" = 001001
fsck.fat -n "$out"
test "$(mdir -b -i "$out" ::/loader/entries/)" = '::/loader/entries/nixos.conf'
grep -Fx 'devicetree /EFI/cepheus/cepheus.dtb' primary
grep -Fx 'linux /EFI/cepheus/Image' primary
grep -Fx 'initrd /EFI/cepheus/initrd' primary
mtype -i "$out" ::/EFI/cepheus/Image | cmp - Image
mtype -i "$out" ::/EFI/cepheus/initrd | cmp - initrd
grep -Fx 'options init=/test/init root=PARTLABEL=test-root rootfstype=ext4 rw console=tty0 rootwait' primary
mtype -i "$out" ::/EFI/cepheus/cepheus.dtb | cmp - board.dtb
mtype -i "$out" ::/EFI/BOOT/BOOTAA64.EFI | cmp - boot.efi
export rootFsType=tmpfs out=tmpfs.img
bash "$packer"
mtype -i "$out" ::/loader/entries/nixos.conf | grep -Fx 'options init=/test/init console=tty0 rootwait'
printf '{}\n' > boot.json
if bash "$packer"; then exit 1; fi

# A previous installation may have several entries sharing the original kernel.
mkdir -p esp/{loader/entries,EFI/nixos}
cp Image initrd esp/EFI/nixos/
cp board.dtb esp/EFI/nixos/cepheus.dtb
sed 's@/EFI/cepheus/@/EFI/nixos/@g' primary > esp/loader/entries/nixos.conf
cp esp/loader/entries/nixos.conf esp/loader/entries/cepheus-ufs.conf
printf 'linux /EFI/nixos/managed.efi\n' > esp/loader/entries/nixos-generation.conf
if run_legacy check esp; then exit 1; fi
mkdir esp/EFI/cepheus-legacy
echo conflict > esp/EFI/cepheus-legacy/Image
if run_legacy migrate esp; then exit 1; fi
grep -Fx 'linux /EFI/nixos/Image' esp/loader/entries/cepheus-ufs.conf
# Migration can leave verified copies in place for a subsequent retry.
rm esp/EFI/cepheus-legacy/Image
run_legacy migrate esp
run_legacy check esp
run_legacy migrate esp
diff -r esp/EFI/nixos esp/EFI/cepheus-legacy
grep -Fx 'linux /EFI/nixos/managed.efi' esp/loader/entries/nixos-generation.conf
for entry in nixos cepheus-ufs; do
  sed 's@/EFI/cepheus/@/EFI/cepheus-legacy/@g' primary | cmp - esp/loader/entries/$entry.conf
done

# Force a partial write without requiring a privileged test mount.
dd if=/dev/zero of=esp/EFI/nixos/large.efi bs=1024 count=64 status=none
printf 'linux /EFI/nixos/large.efi\n' > large-entry
cp large-entry esp/loader/entries/large.conf
if (trap '' XFSZ; ulimit -f 8; run_legacy migrate esp); then exit 1; fi
cmp large-entry esp/loader/entries/large.conf
test -z "$(find esp/EFI/cepheus-legacy -maxdepth 1 -name 'large.efi*' -print -quit)"
run_legacy migrate esp
run_legacy check esp
cmp esp/EFI/nixos/large.efi esp/EFI/cepheus-legacy/large.efi
