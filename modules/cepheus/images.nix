{ config, lib, pkgs, ... }:
let
  native = pkgs.buildPackages;

  makeExt4FS = import (pkgs.path + "/nixos/lib/make-ext4-fs.nix");

  rootfs = makeExt4FS {
    pkgs = native;
    lib = lib;
    storePaths = [ config.system.build.toplevel ];
    volumeLabel = "cepheus-root";
    populateImageCommands = ''
      mkdir -p files/etc files/boot/efi files/var
    '';
    e2fsprogs = native.e2fsprogs;
    libfaketime = native.libfaketime;
    perl = native.perl;
    fakeroot = native.fakeroot;
    zstd = native.zstd;
  };

  systemdBoot = "${config.systemd.package}/lib/systemd/boot/efi/systemd-bootaa64.efi";

  loaderConf = pkgs.writeText "loader.conf" ''
    default nixos.conf
    timeout 3
    editor no
  '';

  esp = native.runCommand "cepheus-esp.img" {
    nativeBuildInputs = with native; [ mtools dosfstools jq ];
  } ''
    bootspec=${config.system.build.toplevel}/boot.json
    kernel=$(jq -r .kernel "$bootspec")
    initrd=$(jq -r .initrd "$bootspec")
    init=$(jq -r .init "$bootspec")
    params=$(jq -r '(.kernelParams // []) | join(" ")' "$bootspec")

    truncate -s ${config.cepheus.espSize} $out
    mkfs.vfat -F 32 -n CEPHEUS-ESP $out

    mmd -i $out ::/EFI ::/EFI/BOOT ::/EFI/systemd ::/EFI/nixos ::/loader ::/loader/entries
    mcopy -i $out ${systemdBoot} ::/EFI/BOOT/BOOTAA64.EFI
    mcopy -i $out ${systemdBoot} ::/EFI/systemd/systemd-bootaa64.efi
    mcopy -i $out "$kernel" ::/EFI/nixos/Image
    mcopy -i $out "$initrd" ::/EFI/nixos/initrd
    mcopy -i $out ${loaderConf} ::/loader/loader.conf

    cat > nixos.conf <<EOF
title NixOS cepheus (tty)
linux /EFI/nixos/Image
initrd /EFI/nixos/initrd
options init=$init root=PARTLABEL=${config.cepheus.rootPartition} rootfstype=ext4 rw rootwait console=tty0 $params
EOF

    mcopy -i $out nixos.conf ::/loader/entries/nixos.conf
  '';
in
{
  system.build.cepheusRootfs = rootfs;
  system.build.cepheusEsp = esp;
}

