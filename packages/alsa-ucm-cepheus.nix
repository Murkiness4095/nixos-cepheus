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
  # The pinned DTS uses a different card model than the Ubuntu port.
  ln -s 'xiaomi cepheus.conf' "$out/conf.d/sm8150/Xiaomi Mi 9.conf"
''
