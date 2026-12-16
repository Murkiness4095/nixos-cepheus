{ config, lib, ... }:
{
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

  fileSystems."/" = {
    device = "/dev/disk/by-partlabel/${config.cepheus.rootPartition}";
    fsType = "ext4";
    autoResize = true;
  };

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
  boot.loader.systemd-boot.enable = true;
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
