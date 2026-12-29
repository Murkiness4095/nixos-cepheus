{
  autoPatchelfHook,
  fetchurl,
  lib,
  libgcc,
  libpulseaudio,
  stdenv,
  zstd,
}:
stdenv.mkDerivation (finalAttrs: {
  pname = "calls-manager";
  version = "2026.12.25.r8-1";

  src = fetchurl {
    url = "https://packages.denialwm.org/phone/aarch64/calls-manager-${finalAttrs.version}-aarch64.pkg.tar.zst";
    hash = "sha256-qMNYrMWu32bY1xHvaVsl3Ni5y+aVMzTiEdKsOwtBIWE=";
  };
  dontUnpack = true;
  nativeBuildInputs = [
    autoPatchelfHook
    zstd
  ];
  buildInputs = [ libgcc ];
  runtimeDependencies = [ libpulseaudio ];

  installPhase = ''
    runHook preInstall
    tar --zstd -xf "$src" usr/bin/calls-manager usr/share/licenses/calls-manager/LICENSE
    install -Dm755 usr/bin/calls-manager "$out/bin/calls-manager"
    install -Dm644 usr/share/licenses/calls-manager/LICENSE "$out/share/licenses/calls-manager/LICENSE"
    runHook postInstall
  '';

  meta = {
    description = "Phonewave incoming call notifications and actions";
    homepage = "https://github.com/denialwm/phonewave/tree/main/services/modem/calls-manager";
    license = lib.licenses.mit;
    mainProgram = "calls-manager";
    platforms = [ "aarch64-linux" ];
  };
})
