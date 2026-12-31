{
  autoPatchelfHook,
  fetchurl,
  lib,
  libgcc,
  libpulseaudio,
  stdenv,
  zstd,
}:
let
  manifest = builtins.fromJSON (builtins.readFile ./denial/apps.json);
  package = manifest.packages.calls-manager;
in
stdenv.mkDerivation {
  pname = "calls-manager";
  version = lib.removeSuffix "-aarch64.pkg.tar.zst" (lib.removePrefix "calls-manager-" package.file);

  src = fetchurl {
    url = "${manifest.repository}/${package.file}";
    inherit (package) hash;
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
}
