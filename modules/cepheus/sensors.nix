# Qualcomm Sensor Core on the SLPI.
#
# The sensors (ICM4x6xx accelerometer/gyro, AK991x compass, TCS3701 light/prox,
# VL53L1 ToF) are not on the AP's I2C buses: the SLPI firmware owns them and
# exposes them over QMI/QRTR. hexagonrpcd serves the sensor configuration and
# registry files to the DSP, libssc speaks the QMI sensor protocol and
# iio-sensor-proxy exposes the result on D-Bus for Denial's auto-rotation.
{
  lib,
  pkgs,
  cepheusSupport,
  ...
}:
let
  sensorData = pkgs.callPackage ../../packages/cepheus-sensor-data.nix {
    inherit cepheusSupport;
  };
  # hardware.sensor.iio would add hid-sensor-hub (a USB HID sensor hub we do
  # not have) to the initrd; the SLPI sensors need no AP-side kernel module.
  iioSensorProxy = pkgs.iio-sensor-proxy.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ../../packages/iio-sensor-proxy/0104-wait-for-sensor-devices.patch
    ];
  });
  # sns_reg reads sns_reg_version, file1/file2 and sns_reg_ctrl
  # next to the registry directory, so the whole persist tree must be
  # served instead of only its registry/ child.
  hexagonrpc = pkgs.hexagonrpc.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./patches/0002-hexagonrpcd-map-the-sensors-registry-directory.patch
      ./patches/0003-hexagonrpcd-allow-sensor-registry-writes.patch
      ./patches/0004-hexagonrpcd-handle-large-and-repeated-file-writes.patch
    ];
  });
in
{
  environment.systemPackages = [ iioSensorProxy ];
  services.dbus.packages = [ iioSensorProxy ];
  services.udev.packages = [ iioSensorProxy ];
  systemd.packages = [
    iioSensorProxy
    hexagonrpc
  ];

  # hexagonrpcd-sdsp runs as this user and serves the SLPI's file requests.
  users.groups.fastrpc = { };
  users.users.fastrpc = {
    isSystemUser = true;
    group = "fastrpc";
  };

  systemd.services."hexagonrpcd-sdsp" = {
    wantedBy = [ "multi-user.target" ];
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

  # iio-sensor-proxy must not claim a sensor before the file server attached.
  systemd.services."iio-sensor-proxy" = {
    wants = [ "hexagonrpcd-sdsp.service" ];
    after = [ "hexagonrpcd-sdsp.service" ];
    serviceConfig = {
      Restart = "on-failure";
      # The SLPI needs a few seconds after hexagonrpcd attaches before its
      # sensor list answers QMI discovery; a failed early probe is not
      # retried until the next udev event.
      ExecStartPre = "${pkgs.coreutils}/bin/sleep 8";
    };
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", GROUP="fastrpc", MODE="0660"
    # The accelerometer axes match the device axes (vendor .orient is +x+y+z).
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel", ENV{ACCEL_MOUNT_MATRIX}="1, 0, 0; 0, 1, 0; 0, 0, 1", TAG+="systemd", ENV{SYSTEMD_WANTS}+="hexagonrpcd-sdsp.service"
  '';
}
