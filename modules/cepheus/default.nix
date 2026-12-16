{ config, lib, cepheusLinux, pkgs, ... }:
let
  # The upstream config embeds GPU firmware from an absolute path on the
  # author's machine. Drop it for now; the TTY image does not need GPU
  # firmware, and it can be reinstated from a proper firmware package later.
  cepheusConfigText = lib.concatStringsSep "\n" (
    map (
      line:
      if lib.hasPrefix "CONFIG_EXTRA_FIRMWARE=" line then
        "CONFIG_EXTRA_FIRMWARE=\"\""
      else
        line
    ) (builtins.filter (line: !(lib.hasPrefix "CONFIG_EXTRA_FIRMWARE_DIR=" line)) (
      lib.splitString "\n" (builtins.readFile "${cepheusLinux}/cepheus/cepheus.config")
    ))
  );

  cepheusConfig = pkgs.buildPackages.writeText "cepheus-kernel.config" cepheusConfigText;

  # linuxManualConfig only reads configfile at eval time when it is a path.
  # Ours is a derivation, so parse it the same way build.nix's readConfig does
  # and pass the result explicitly; otherwise it assumes CONFIG_MODULES is off,
  # the kernel gets no `modules` output, and the modules tree falls back to
  # `out` and fails in depmod with "Bad version passed .".
  cepheusConfigAttrs = lib.listToAttrs (
    lib.concatMap (
      line:
      let
        match = lib.match "(CONFIG_[^=]+)=([ym])" line;
      in
      lib.optional (match != null) {
        name = lib.elemAt match 0;
        value = lib.elemAt match 1;
      }
    ) (lib.splitString "\n" cepheusConfigText)
  );

  cepheusKernel = pkgs.linuxManualConfig {
    version = "7.0.0";
    modDirVersion = "7.0.0-sm8150";
    src = cepheusLinux;
    configfile = cepheusConfig;
    config = cepheusConfigAttrs;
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

