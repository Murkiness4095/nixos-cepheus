# Qualcomm SSC sensor configuration, registry and DSP libraries served to the
# SLPI by hexagonrpcd. The layout matches hexagonrpcd's HexagonFS:
#   sensors/config   -> /vendor/etc/sensors/config
#   sensors/sns_reg.conf -> /vendor/etc/sensors/sns_reg_config
#   sensors/registry -> /mnt/vendor/persist/sensors/registry
#   dsp/sdsp         -> /usr/lib/qcom/adsp
#   acdb, socinfo    -> /vendor/etc/acdbdata, /sys/devices/soc0
{
  runCommand,
  cepheusSupport,
  hexagonrpc,
}:
let
  src = "${cepheusSupport}/firmware-xiaomi-cepheus/usr/share/qcom";
in
runCommand "cepheus-sensor-data" { } ''
  mkdir -p "$out/share/qcom/cepheus"
  cd "$out/share/qcom/cepheus"

  cp -r --no-preserve=mode ${src}/sensors .
  mv sensors/sns_reg_config sensors/sns_reg.conf

  # The SLPI sensor process compiles registry entries from the matching sensor
  # JSONs on-device. Generate the same CEPHEUS/SM8150 registry at build time;
  # the checked-in persist registry contains only empty group placeholders.
  rm -rf sensors/registry/registry
  mkdir -p sensors/registry/registry
  ${hexagonrpc.tools}/bin/sscregistrygen \
    -p CEPHEUS \
    -s 339 \
    sensors/config \
    sensors/registry/registry
  test -s sensors/registry/registry/icm4x6xx_0
  test -s sensors/registry/registry/icm4x6xx_0.accel

  cp -r --no-preserve=mode ${src}/dsp .
  cp -r --no-preserve=mode ${src}/acdb .
  cp -r --no-preserve=mode ${src}/socinfo .
''
