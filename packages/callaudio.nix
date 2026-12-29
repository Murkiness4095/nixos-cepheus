{
  alsa-lib,
  lib,
  phonewave,
  pipewire,
  pkg-config,
  rustPlatform,
}:
let
  src = phonewave + "/services/audio/callaudio";
in
rustPlatform.buildRustPackage {
  pname = "callaudio";
  version = "0.1.0";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    alsa-lib
    pipewire
  ];

  postInstall = ''
    install -Dm644 ${src}/packaging/callaudio.service "$out/lib/systemd/user/callaudio.service"
    install -Dm644 ${src}/packaging/org.callaudio.service "$out/share/dbus-1/services/org.callaudio.service"
    substituteInPlace \
      "$out/lib/systemd/user/callaudio.service" \
      "$out/share/dbus-1/services/org.callaudio.service" \
      --replace-fail /usr/bin/callaudio "$out/bin/callaudio"
  '';

  meta = {
    description = "Routes Phonewave modem calls through ALSA and PipeWire";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/audio/callaudio";
    license = lib.licenses.mit;
    mainProgram = "callaudio";
  };
}
