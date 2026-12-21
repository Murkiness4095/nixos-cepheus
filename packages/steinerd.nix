{
  lib,
  rustPlatform,
  phonewave,
}:
let
  src = phonewave + "/services/sensors/steinerd";
in
rustPlatform.buildRustPackage {
  pname = "steinerd";
  version = "0.1.0";
  inherit src;

  cargoLock.lockFile = "${src}/Cargo.lock";

  postInstall = ''
    install -Dm644 ${src}/packaging/steinerd.service \
      "$out/lib/systemd/system/steinerd.service"
    substituteInPlace "$out/lib/systemd/system/steinerd.service" \
      --replace-fail /usr/bin/steinerd "$out/bin/steinerd"

    install -Dm644 ${src}/packaging/org.steinerd.service \
      "$out/share/dbus-1/system-services/org.steinerd.service"
    substituteInPlace "$out/share/dbus-1/system-services/org.steinerd.service" \
      --replace-fail /usr/bin/steinerd "$out/bin/steinerd"

    install -Dm644 ${src}/packaging/org.steinerd.conf \
      "$out/share/dbus-1/system.d/org.steinerd.conf"
    install -Dm644 ${src}/packaging/70-steinerd-usf.rules \
      "$out/lib/udev/rules.d/70-steinerd-usf.rules"
  '';

  meta = {
    description = "Qualcomm Snapdragon Sensor Core service over QRTR";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/sensors/steinerd";
    license = lib.licenses.gpl3Plus;
    mainProgram = "steinerd";
    platforms = [ "aarch64-linux" ];
  };
}
