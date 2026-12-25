{ runCommand, cepheusSupport }:
let
  src = "${cepheusSupport}/firmware-xiaomi-cepheus/usr/lib/firmware";
  device = "qcom/sm8150/xiaomi/cepheus";
  early = [
    "qcom/a630_sqe.fw"
    "qcom/a640_gmu.bin"
    "${device}/a640_zap.mbn"
    "${device}/adsp.mbn"
    "${device}/slpi.mbn"
  ];
in
runCommand "firmware-cepheus" { passthru = { inherit early; }; } ''
  cd ${src}
  mkdir -p "$out/lib/firmware"
  for file in ${builtins.concatStringsSep " " early} \
    ${device}/ipa_fws.mbn \
    ath10k/WCN3990/hw1.0/{board-2,firmware-5}.bin \
    qca/{crbtfw21.tlv,crnv21.bin} cirrus/*; do
    install -Dm644 "$file" "$out/lib/firmware/$file"
  done
''
