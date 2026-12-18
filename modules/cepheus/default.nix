{ lib, ... }:
{
  imports = [
    ./cache.nix
    ./kernel.nix
    ./boot.nix
    ./tmpfs-root.nix
    ./firmware.nix
    ./wifi.nix
    ./audio.nix
    ./sensors.nix
    ./usb-network.nix
    ./images.nix
  ];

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
    services.upower.enable = lib.mkDefault true;

    # Denial drives the flash/torch LED from the session; give the seat user
    # access to it (systemd-logind applies the uaccess ACL).
    services.udev.extraRules = ''
      SUBSYSTEM=="leds", KERNEL=="*:flash*", TAG+="uaccess"
    '';
  };
}
