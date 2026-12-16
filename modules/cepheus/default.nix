{ config, lib, cepheusLinux, pkgs, ... }:
let
  cepheusKernel = pkgs.linuxManualConfig {
    version = "7.0.0";
    modDirVersion = "7.0.0-sm8150";
    src = cepheusLinux;
    configfile = "${cepheusLinux}/cepheus/cepheus.config";
    features = {
      efiBootStub = true;
    };
    extraMeta.branch = "7.0";
  };
in
{
  imports = [ ./images.nix ];

  options.cepheus = {
    rootPartition = lib.mkOption {
      type = lib.types.str;
      default = "mindowswin";
      description = "GPT partition label of the ext4 root partition.";
    };

    espPartition = lib.mkOption {
      type = lib.types.str;
      default = "mindowsesp";
      description = "GPT partition label of the EFI system partition.";
    };

    espSize = lib.mkOption {
      type = lib.types.str;
      default = "512M";
      description = "Size of the generated ESP image.";
    };
  };

  config = {
    boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor cepheusKernel);

    boot.kernelParams = [
      "console=tty0"
      "loglevel=7"
      "rootwait"
    ];

    # Mu UEFI already hands the device tree to the OS.
    boot.loader.systemd-boot.installDeviceTree = lib.mkDefault false;

    nix.settings.experimental-features = [ "nix-command" "flakes" ];
  };
}

