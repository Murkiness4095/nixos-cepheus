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
  hardware.bluetooth.enable = true;

  # systemd-rfkill restores the controller's saved state after bluetooth.service
  # can start. Unblock before BlueZ attempts to power the controller.
  systemd.services.cepheus-bluetooth-rfkill = {
    description = "Unblock Cepheus Bluetooth controller";
    wantedBy = [ "bluetooth.service" ];
    before = [ "bluetooth.service" ];
    after = [ "systemd-rfkill.service" ];
    wants = [ "systemd-rfkill.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${pkgs.util-linux}/bin/rfkill unblock bluetooth";
    };
  };
}
