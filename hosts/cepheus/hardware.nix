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

  boot.initrd.availableKernelModules = [
    "ufs_qcom"
    "phy_qcom_qmp_ufs"
    "ext4"
  ];

  boot.supportedFilesystems = [ "ext4" "vfat" ];
}

