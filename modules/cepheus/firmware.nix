{ pkgs, cepheusSupport, ... }:
let
  firmware = pkgs.buildPackages.callPackage ../../packages/firmware-cepheus.nix {
    inherit cepheusSupport;
  };
in
{
  hardware.firmware = [ firmware ];
  hardware.wirelessRegulatoryDatabase = true;
  # DRM and the ADSP remote processor are built into the kernel.
  boot.initrd.extraFirmwarePaths = firmware.early;
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = false;
  };
}
