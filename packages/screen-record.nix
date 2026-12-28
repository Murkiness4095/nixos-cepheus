{
  ffmpeg,
  lib,
  libdrm,
  libgbm,
  libGL,
  makeWrapper,
  phonewave,
  rustPlatform,
}:
let
  src = phonewave + "/services/screen/screen-record";
in
rustPlatform.buildRustPackage {
  pname = "screen-record";
  version = "0.1.0";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";
  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [ libdrm libgbm ];

  postInstall = ''
    wrapProgram "$out/bin/screen-record" \
      --prefix PATH : ${lib.makeBinPath [ ffmpeg ]} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libGL ]}
  '';

  meta = {
    description = "Phonewave screen recorder for Denial";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/screen/screen-record";
    license = lib.licenses.mit;
    mainProgram = "screen-record";
    platforms = [ "aarch64-linux" ];
  };
}
