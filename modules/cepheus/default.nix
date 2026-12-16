{ config, lib, cepheusLinux, pkgs, ... }:
let
  # The upstream config embeds GPU firmware from an absolute path on the
  # author's machine. Drop it for now; the TTY image does not need GPU
  # firmware, and it can be reinstated from a proper firmware package later.
  cepheusConfig = pkgs.buildPackages.runCommand "cepheus-kernel.config" { } ''
    sed -e 's|^CONFIG_EXTRA_FIRMWARE=.*|CONFIG_EXTRA_FIRMWARE=""|' \
        -e '/^CONFIG_EXTRA_FIRMWARE_DIR=/d' \
        ${cepheusLinux}/cepheus/cepheus.config > $out
  '';

  cepheusKernel = pkgs.linuxManualConfig {
    version = "7.0.0";
    modDirVersion = "7.0.0-sm8150";
    src = cepheusLinux;
    configfile = cepheusConfig;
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

    username = lib.mkOption {
      type = lib.types.str;
      default = "cepheus";
      description = "Username of the primary image user.";
    };

    password = lib.mkOption {
      type = lib.types.str;
      default = "cepheus";
      description = "Initial password of the primary image user (testing only, stored in the Nix store).";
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

