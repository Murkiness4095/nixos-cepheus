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
  patches = [ ./callaudio-start-voice-pcm.patch ];

  cargoLock.lockFile = "${src}/Cargo.lock";
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    alsa-lib
    pipewire
  ];

  meta = {
    description = "Routes Phonewave modem calls through ALSA and PipeWire";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/audio/callaudio";
    license = lib.licenses.mit;
    mainProgram = "callaudio";
  };
}
