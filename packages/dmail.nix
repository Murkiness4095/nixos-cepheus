{
  coreutils,
  lib,
  rustPlatform,
  phonewave,
}:
let
  src = phonewave + "/services/modem/dmail";
in
rustPlatform.buildRustPackage {
  pname = "dmail";
  version = "0.1.0";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  postInstall = ''
    install -Dm644 ${src}/packaging/dmail.service \
      "$out/lib/systemd/system/dmail.service"
    substituteInPlace "$out/lib/systemd/system/dmail.service" \
      --replace-fail /usr/bin/dmail "$out/bin/dmail" \
      --replace-fail /bin/kill ${coreutils}/bin/kill
    install -Dm644 ${src}/packaging/org.dmail.conf \
      "$out/share/dbus-1/system.d/org.dmail.conf"
  '';

  meta = {
    description = "Phonewave Qualcomm modem service over QRTR";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/modem/dmail";
    license = lib.licenses.mit;
    mainProgram = "dmail";
    platforms = [ "aarch64-linux" ];
  };
}
