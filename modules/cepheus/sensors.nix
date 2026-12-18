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
    patches = (old.patches or [ ]) ++ [ ../../packages/iio-sensor-proxy/0104-wait-for-sensor-devices.patch ];
  });
in
{
  environment.systemPackages = [ iioSensorProxy ];
  services.dbus.packages = [ iioSensorProxy ];
  services.udev.packages = [ iioSensorProxy ];
  systemd.packages = [
    iioSensorProxy
    pkgs.hexagonrpc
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
        "${pkgs.hexagonrpc}/bin/hexagonrpcd -f /dev/fastrpc-sdsp -d sdsp -s -R ${sensorData}/share/qcom/cepheus"
      ];
      Restart = "always";
      RestartSec = "3";
    };
  };

  # iio-sensor-proxy must not claim a sensor before the file server attached.
  systemd.services."iio-sensor-proxy" = {
    wants = [ "hexagonrpcd-sdsp.service" ];
    after = [ "hexagonrpcd-sdsp.service" ];
    serviceConfig.Restart = "on-failure";
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", GROUP="fastrpc", MODE="0660"
    # The accelerometer axes match the device axes (vendor .orient is +x+y+z).
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel", ENV{ACCEL_MOUNT_MATRIX}="1, 0, 0; 0, 1, 0; 0, 0, 1", TAG+="systemd", ENV{SYSTEMD_WANTS}+="hexagonrpcd-sdsp.service"
  '';
}
