{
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
      --replace-fail /usr/bin/dmail "$out/bin/dmail"
    install -Dm644 ${src}/packaging/dmail.sysusers \
      "$out/lib/sysusers.d/dmail.conf"
    install -Dm644 ${src}/packaging/org.dmail.conf \
      "$out/share/dbus-1/system.d/org.dmail.conf"
    install -Dm644 ${src}/packaging/modem-setup \
      "$out/lib/dmail/modem-setup"
    substituteInPlace "$out/lib/dmail/modem-setup" \
      --replace-fail 'systemctl start rmtfs.service tqftpserv.service' \
        'systemctl start cepheus-rmtfs.service cepheus-tqftp.service'
  '';

  meta = {
    description = "Phonewave Qualcomm modem service over QRTR";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/modem/dmail";
    license = lib.licenses.mit;
    mainProgram = "dmail";
    platforms = [ "aarch64-linux" ];
  };
}
