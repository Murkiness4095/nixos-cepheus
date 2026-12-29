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
  chmod u+w "$out/conf.d/sm8150" "$out/conf.d/sm8150/xiaomi cepheus.conf" "$out/xiaomi/cepheus"
  # The pinned DTS uses a different card model / long name than the Ubuntu port.
  ln -s 'xiaomi cepheus.conf' "$out/conf.d/sm8150/Xiaomi Mi 9.conf"
  ln -s 'xiaomi cepheus.conf' "$out/conf.d/sm8150/XiaoMi-Mi9-Cepheus-XiaoMi9.conf"
  install -m644 ${./VoiceCall.conf} "$out/xiaomi/cepheus/VoiceCall.conf"
  cat >> "$out/conf.d/sm8150/xiaomi cepheus.conf" <<'EOF'

  SectionUseCase."Voice Call" {
      File "/xiaomi/cepheus/VoiceCall.conf"
      Comment "Modem voice calls"
  }
  EOF

  # Ensure MultiMedia1 has a backend DAI enabled when probing HiFi, and
  # match the DTS slimcap-dai-link (SLIMBUS_0_TX) instead of SLIMBUS_5_TX.
  # The TX mixer is named "<frontend> Mixer <backend>" by q6routing, unlike
  # the RX mixer which is "<backend> Audio Mixer <frontend>".
  substituteInPlace "$out/xiaomi/cepheus/HiFi.conf" \
    --replace-fail $'Value {\n\t\tTQ "HiFi"\n\t}' $'Value {\n\t\tTQ "HiFi"\n\t}\n\tEnableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 1"\n\t]\n\tDisableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 0"\n\t]' \
    --replace-fail 'SLIMBUS_5_TX Audio Mixer MultiMedia1' 'MultiMedia1 Mixer SLIMBUS_0_TX'

  # The internal microphone capture path is not usable yet: probing its UCM
  # device makes WirePlumber reject the complete HiFi profile, including the
  # working speaker path. Keep the speaker profile available until capture is
  # fixed in the audio driver.
  sed -i '/^SectionDevice\."InternalMic" {$/,$d' "$out/xiaomi/cepheus/HiFi.conf"

  # The CS35L41 speaker amp comes up at 0 dB: drive the analogue stage to its
  # 15/20 setting and the digital stage to the level the port was tuned with.
  # ASP is the default PCM source but is set explicitly so the DSP1 firmware
  # is never loaded (it fails with -110 on this device).
  substituteInPlace "$out/xiaomi/cepheus/HiFi.conf" \
    --replace-fail $'SectionDevice."Speaker" {\n\tComment "Internal Speaker"\n\n\tEnableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 1"\n\t]' \
    $'SectionDevice."Speaker" {\n\tComment "Internal Speaker"\n\n\tEnableSequence [\n\t\tcset "name=\x27QUAT_MI2S_RX Audio Mixer MultiMedia1\x27 1"\n\t\tcset "name=\x27Speaker PCM Source\x27 \x27ASP\x27"\n\t\tcset "name=\x27Speaker Digital PCM Volume\x27 817"\n\t\tcset "name=\x27Speaker Analog PCM Volume\x27 15"\n\t]'
''
