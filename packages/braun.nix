{
  lib,
  makeWrapper,
  phonewave,
  rustPlatform,
  vulkan-loader,
}:
let
  braunSrc = phonewave + "/services/camera/braun";
in
rustPlatform.buildRustPackage {
  pname = "braun";
  version = "0.1.0";
  src = phonewave;
  # The calibration test reads devices/ from the Phonewave repository root.
  setSourceRoot = ''sourceRoot="$(stripHash "$src")/services/camera/braun"'';

  cargoLock.lockFile = "${braunSrc}/Cargo.lock";
  nativeBuildInputs = [ makeWrapper ];

  postPatch = ''
    substituteInPlace src/profile.rs \
      --replace-fail /usr/share/braun/sensors "$out/share/braun/sensors"
  '';

  postInstall = ''
    wrapProgram "$out/bin/braun" \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ vulkan-loader ]}
    install -Dm644 ${braunSrc}/packaging/braun.service \
      "$out/lib/systemd/system/braun.service"
    install -Dm644 ${braunSrc}/packaging/org.braun.service \
      "$out/share/dbus-1/system-services/org.braun.service"
    install -Dm644 ${braunSrc}/packaging/org.braun.conf \
      "$out/share/dbus-1/system.d/org.braun.conf"
    substituteInPlace \
      "$out/lib/systemd/system/braun.service" \
      "$out/share/dbus-1/system-services/org.braun.service" \
      --replace-fail /usr/bin/braun "$out/bin/braun"
    install -Dm644 -t "$out/share/braun/sensors" ${braunSrc}/sensors/*.toml
    install -Dm644 ${./braun/imx481.toml} "$out/share/braun/sensors/imx481.toml"
    install -Dm644 ${./braun/s5k3t1.toml} "$out/share/braun/sensors/s5k3t1.toml"
  '';

  meta = {
    description = "Phonewave camera service for Qualcomm CAMSS";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/camera/braun";
    license = lib.licenses.mit;
    mainProgram = "braun";
    platforms = [ "aarch64-linux" ];
  };
}
