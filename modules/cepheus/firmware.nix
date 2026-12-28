{ pkgs, cepheusSupport, ... }:
let
  firmware = pkgs.buildPackages.callPackage ../../packages/firmware-cepheus.nix {
    inherit cepheusSupport;
  };
  gfcepFirmware = pkgs.buildPackages.runCommand "cepheus-gfcep-firmware-link" {
    passthru.compressFirmware = false;
  } ''
    mkdir -p "$out/lib/firmware"
    for file in gfcep.mdt gfcep.b00 gfcep.b01 gfcep.b02 gfcep.b03 gfcep.b04 gfcep.b05 gfcep.b06 gfcep.b07; do
      ln -s "/run/cepheus/modem/image/$file" "$out/lib/firmware/$file"
    done
  '';
in
{
  hardware.firmware = [ firmware gfcepFirmware ];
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
