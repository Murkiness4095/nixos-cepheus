{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  zstd,
  alsa-lib,
  at-spi2-atk,
  cairo,
  cups,
  dbus,
  ffmpeg,
  fontconfig,
  freetype,
  glib,
  gtk3,
  libGL,
  libdrm,
  libgbm,
  libX11,
  libXcomposite,
  libXdamage,
  libXfixes,
  libXrandr,
  libXtst,
  libxcb,
  libxkbcommon,
  mesa,
  nspr,
  nss,
  pango,
  pipewire,
  stdenvNoCC,
  vulkan-loader,
  wayland,
}:
let
  manifest = builtins.fromJSON (builtins.readFile ./denial/apps.json);
  archive =
    name:
    let
      package = manifest.packages.${name};
    in
    fetchurl {
      name = package.file;
      url = "${manifest.repository}/${package.file}";
      hash = package.hash;
    };
  archives = map archive [
    "denial-app-calls"
    "denial-app-camera"
    "denial-app-clock"
    "denial-app-files"
    "denial-app-gallery"
    "denial-app-messages"
    "denial-app-sensors"
    "vector5"
  ];
in
stdenv.mkDerivation {
  pname = "denial-mobile-apps";
  version = "2026.12.22";
  srcs = archives;
  dontUnpack = true;

  nativeBuildInputs = [
    autoPatchelfHook
    zstd
  ];
  buildInputs = [
    alsa-lib
    at-spi2-atk
    cairo
    cups
    dbus
    ffmpeg
    fontconfig
    freetype
    glib
    gtk3
    libGL
    libdrm
    libgbm
    libX11
    libXcomposite
    libXdamage
    libXfixes
    libXrandr
    libXtst
    libxcb
    libxkbcommon
    mesa
    nspr
    nss
    pango
    pipewire
    stdenvNoCC.cc.lib
    vulkan-loader
    wayland
  ];

  # These are prebuilt aarch64 packages. Keep the binaries intact and apply
  # the Nix ELF interpreter and library paths in postFixup.
  dontAutoPatchelf = true;
  dontPatchELF = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out"
    for archive in $srcs; do
      stage="$TMPDIR/$(basename "$archive" .pkg.tar.zst)"
      mkdir -p "$stage"
      tar --zstd --extract --file="$archive" --directory="$stage"
      cp -a "$stage/usr/." "$out/"
    done

    for desktop in "$out/share/applications/"*.desktop; do
      substituteInPlace "$desktop" \
        --replace-fail '/usr/lib/denial-apps/' "$out/lib/denial-apps/" \
        --replace-fail '/usr/lib/vector5/' "$out/lib/vector5/"
    done

    for unit in "$out/lib/systemd/"{system,user}/*.service; do
      if [ -f "$unit" ]; then
        substituteInPlace "$unit" \
          --replace-fail '/usr/lib/denial-apps/' "$out/lib/denial-apps/" \
          --replace-fail '/usr/lib/vector5/' "$out/lib/vector5/"
      fi
    done

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf "$out/lib/denial-apps" "$out/lib/vector5"
  '';

  meta = {
    description = "Official Denial Mobile phone applications";
    homepage = "https://github.com/denialwm/denial-apps";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
  };
}
