# Qualcomm SSC sensor configuration, registry and DSP libraries served to the
# SLPI by hexagonrpcd. The layout matches hexagonrpcd's HexagonFS:
#   sensors/config   -> /vendor/etc/sensors/config
#   sensors/sns_reg.conf -> /vendor/etc/sensors/sns_reg_config
#   sensors/registry -> /mnt/vendor/persist/sensors/registry
#   dsp/sdsp         -> /usr/lib/qcom/adsp
#   acdb, socinfo    -> /vendor/etc/acdbdata, /sys/devices/soc0
{
  runCommand,
  fetchurl,
  cepheusSupport,
  hexagonrpc,
}:
let
  src = "${cepheusSupport}/firmware-xiaomi-cepheus/usr/share/qcom";
  # LOS 24's cepheus vendor config identifies the fitted part as an
  # ST LSM6DS3C, not the unrelated InvenSense ICM4x6xx currently in the
  # generic firmware bundle. Pin only the two JSON inputs used by SSC.
  lsm6ds3c = fetchurl {
    url = "https://raw.githubusercontent.com/xiaomi-sm8150-devs/proprietary_vendor_xiaomi_cepheus/131cc606979c4cb11c8783393764b5f6390084d7/proprietary/vendor/etc/sensors/config/lsm6ds3c_0.json";
    hash = "sha256:3ad0e17e82e3b39100d299dd736e722e1362756c4fc52bcda98a4868f70d9ea8";
  };
  sm8150Lsm6ds3c = fetchurl {
    url = "https://raw.githubusercontent.com/xiaomi-sm8150-devs/proprietary_vendor_xiaomi_cepheus/131cc606979c4cb11c8783393764b5f6390084d7/proprietary/vendor/etc/sensors/config/sm8150_lsm6ds3c_0.json";
    hash = "sha256:2f32959a20729b8602eb3e7fb20e05872e71cf59bd28b5861fbc54fcdbafdcc3";
  };
in
runCommand "cepheus-sensor-data" { } ''
  mkdir -p "$out/share/qcom/cepheus"
  cd "$out/share/qcom/cepheus"

  cp -r --no-preserve=mode ${src}/sensors .
  mv sensors/sns_reg_config sensors/sns_reg.conf

  # LOS 24 identifies Cepheus's motion sensor as an ST LSM6DS3C. Do not
  # ship the generic bundle's ICM4x6xx configuration for this device.
  rm sensors/config/icm4x6xx_0.json sensors/config/sm8150_icm4x6xx_0.json
  cp ${lsm6ds3c} sensors/config/lsm6ds3c_0.json
  cp ${sm8150Lsm6ds3c} sensors/config/sm8150_lsm6ds3c_0.json

  # Generate the CEPHEUS/SM8150 registry at build time from the matching
  # sensor JSONs rather than shipping placeholder persist entries.
  rm -rf sensors/registry/registry
  mkdir -p sensors/registry/registry
  ${hexagonrpc.tools}/bin/sscregistrygen \
    -p CEPHEUS \
    -s 339 \
    sensors/config \
    sensors/registry/registry
  test -s sensors/registry/registry/lsm6ds3c_0
  test -s sensors/registry/registry/lsm6ds3c_0.accel
  test ! -e sensors/registry/registry/icm4x6xx_0

  cp -r --no-preserve=mode ${src}/dsp .
  cp -r --no-preserve=mode ${src}/acdb .
  cp -r --no-preserve=mode ${src}/socinfo .
''
