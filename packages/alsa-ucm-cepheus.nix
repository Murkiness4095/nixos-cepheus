{
  runCommand,
  alsa-ucm-conf,
  cepheusSupport,
}:
runCommand "alsa-ucm-cepheus" { } ''
  mkdir -p "$out"
  cp -r ${alsa-ucm-conf}/share/alsa/ucm2/. "$out/"
  chmod -R u+w "$out"
  cp -r ${cepheusSupport}/alsa-xiaomi-cepheus/usr/share/alsa/ucm2/. "$out/"
  chmod u+w "$out/conf.d/sm8150"
  # The pinned DTS uses a different card model / long name than the Ubuntu port.
  ln -s 'xiaomi cepheus.conf' "$out/conf.d/sm8150/Xiaomi Mi 9.conf"
  ln -s 'xiaomi cepheus.conf' "$out/conf.d/sm8150/XiaoMi-Mi9-Cepheus-XiaoMi9.conf"

  # Ensure MultiMedia1 has a backend DAI enabled when probing HiFi, and
  # match the DTS slimcap-dai-link (SLIMBUS_0_TX) instead of SLIMBUS_5_TX.
  substituteInPlace "$out/xiaomi/cepheus/HiFi.conf" \
    --replace-fail 'TQ "HiFi"' $'TQ "HiFi"\n\t}\n\tEnableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 1"\n\t]\n\tDisableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 0"\n\t' \
    --replace-fail 'SLIMBUS_5_TX' 'SLIMBUS_0_TX'
''
