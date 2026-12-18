# Qualcomm SSC sensor configuration, registry and DSP libraries served to the
# SLPI by hexagonrpcd. The layout matches hexagonrpcd's HexagonFS:
#   sensors/config   -> /vendor/etc/sensors/config
#   sensors/sns_reg.conf -> /vendor/etc/sensors/sns_reg_config
#   sensors/registry -> /mnt/vendor/persist/sensors/registry/registry
#   dsp/sdsp         -> /usr/lib/qcom/adsp
#   acdb, socinfo    -> /vendor/etc/acdbdata, /sys/devices/soc0
{ runCommand, cepheusSupport }:
let
  src = "${cepheusSupport}/firmware-xiaomi-cepheus/usr/share/qcom";
in
runCommand "cepheus-sensor-data" { } ''
  mkdir -p "$out/share/qcom/cepheus"
  cd "$out/share/qcom/cepheus"

  cp -r --no-preserve=mode ${src}/sensors .
  mv sensors/sns_reg_config sensors/sns_reg.conf
  mv sensors/registry/registry sensors/registry.tmp
  rm -rf sensors/registry
  mv sensors/registry.tmp sensors/registry

  cp -r --no-preserve=mode ${src}/dsp .
  cp -r --no-preserve=mode ${src}/acdb .
  cp -r --no-preserve=mode ${src}/socinfo .
''
