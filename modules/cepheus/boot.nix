{
  config,
  lib,
  pkgs,
  ...
}:
{
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

  fileSystems."/boot/efi" = {
    device = "/dev/disk/by-partlabel/${config.cepheus.espPartition}";
    fsType = "vfat";
    options = [ "umask=0077" ];
  };

  # The Mi 9 boots from UFS. The generic PC storage and TPM drivers are
  # absent, and this kernel handles ext2 through ext4.
  boot.initrd = {
    includeDefaultModules = false;
    systemd.tpm2.enable = false;
    availableKernelModules = {
      ext2 = lib.mkForce false;
      ufs_qcom = true;
      phy_qcom_qmp_ufs = true;
      ext4 = true;
    };
  };

  boot.supportedFilesystems = [
    "ext4"
    "vfat"
  ];
  boot.loader.systemd-boot = {
    enable = true;
    editor = lib.mkDefault false;
    # The 512 MiB ESP also holds the original image and manual rescue entries.
    configurationLimit = lib.mkDefault 3;
    bootCounting = {
      enable = lib.mkDefault true;
      tries = lib.mkDefault 2;
    };
  };
  # Boot counting only works if a successful boot clears the counter.
  # Nothing pulls boot-complete.target in by default, so every boot of a
  # good generation counted as a failure and the entry was dropped after
  # `tries` reboots.
  systemd.targets.boot-complete.enable = true;
  systemd.targets.boot-complete.wantedBy = [ "default.target" ];
  system.preSwitchChecks.cepheus-esp = ''
    case "$2" in
      boot|switch)
        ${pkgs.util-linux}/bin/mountpoint -q /boot/efi || {
          echo 'Missing ESP at /boot/efi' >&2
          exit 1
        }
        ${pkgs.runtimeShell} ${./legacy-esp.sh} check /boot/efi
        ;;
    esac
  '';
  boot.loader.efi.canTouchEfiVariables = false;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";
  boot.loader.timeout = 3;

  hardware.deviceTree.name = "qcom/sm8150-xiaomi-cepheus.dtb";
  boot.kernelParams = [
    "console=tty0"
    "loglevel=7"
    "rootwait"
  ];
}
