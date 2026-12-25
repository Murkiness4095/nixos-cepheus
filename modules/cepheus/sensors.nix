# Qualcomm Sensor Core on the SLPI.
#
# The sensors (ICM4x6xx accelerometer/gyro, AK991x compass, TCS3701 light/prox,
# VL53L1 ToF) are not on the AP's I2C buses: the SLPI firmware owns them and
# exposes them over QMI/QRTR. hexagonrpcd serves sensor configuration and
# registry files to the DSP; steinerd reads the sensor core and publishes its
# readings on D-Bus for Denial's auto-rotation.
{
  lib,
  pkgs,
  cepheusSupport,
  phonewave,
  ...
}:
let
  sensorData = pkgs.callPackage ../../packages/cepheus-sensor-data.nix {
    inherit cepheusSupport;
  };
  steinerd = pkgs.callPackage ../../packages/steinerd.nix { inherit phonewave; };
  # Keep the upstream virtual registry directory layout. The DSP expects
  # /persist/sensors/registry/registry/<file>; the writable registry patches
  # handle updates to the mapped files without flattening that path.
  hexagonrpc = pkgs.hexagonrpc.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./patches/0003-hexagonrpcd-allow-sensor-registry-writes.patch
      ./patches/0004-hexagonrpcd-handle-large-and-repeated-file-writes.patch
      ./patches/0005-hexagonrpcd-map-sensor-registry-control-files.patch
    ];
  });
in
{
  environment.systemPackages = [ steinerd ];
  services.dbus.packages = [ steinerd ];
  systemd.packages = [ hexagonrpc steinerd ];

  # hexagonrpcd-sdsp runs as this user and serves the SLPI's file requests.
  users.groups.fastrpc = { };
  users.users.fastrpc = {
    isSystemUser = true;
    group = "fastrpc";
  };

  # Start when FastRPC enumerates, even if the SDSP arrives after boot.
  systemd.services."hexagonrpcd-sdsp" = {
    bindsTo = [ "dev-fastrpc\\x2dsdsp.device" ];
    after = [ "dev-fastrpc\\x2dsdsp.device" ];
    serviceConfig = {
      # Clear ExecStart= from hexagonrpc's packaged unit before overriding it.
      ExecStart = [
        ""
        "${hexagonrpc}/bin/hexagonrpcd -f /dev/fastrpc-sdsp -d sdsp -s -R /var/lib/qcom/cepheus"
      ];
      Restart = "always";
      RestartSec = "3";
    };
  };

  # The DSP writes temp.json back into the registry tree, so hexagonrpcd
  # cannot serve the read-only store path directly. Seed a mutable copy
  # whenever the packaged data changes.
  systemd.services."cepheus-sensors-data" = {
    description = "Seed the Qualcomm SSC sensor data served to the SLPI";
    before = [ "hexagonrpcd-sdsp.service" ];
    requiredBy = [ "hexagonrpcd-sdsp.service" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    path = [ pkgs.coreutils ];
    script = ''
      src=${sensorData}/share/qcom/cepheus
      if [ "$(cat /var/lib/qcom/cepheus/.nix-source 2>/dev/null)" != "$src" ]; then
        mkdir -p /var/lib/qcom/cepheus
        find /var/lib/qcom/cepheus -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
        cp -r --no-preserve=mode,ownership "$src"/. /var/lib/qcom/cepheus/
        chown -R fastrpc:fastrpc /var/lib/qcom/cepheus
        echo "$src" > /var/lib/qcom/cepheus/.nix-source
      fi
    '';
  };

  # steinerd discovers the Snapdragon Sensor Core on QRTR service 400 and
  # exposes its readings on org.steinerd, which Denial consumes directly.
  # Keep the D-Bus service available while the sensor DSP enumerates or restarts.
  systemd.services.steinerd.wantedBy = [ "multi-user.target" ];

  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", GROUP="fastrpc", MODE="0660"
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp", TAG+="systemd", ENV{SYSTEMD_WANTS}+="hexagonrpcd-sdsp.service"
  '';
}
