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
    stdenv.cc.cc.lib
    vulkan-loader
    wayland
  ];

  # gpui loads Wayland, EGL/GLES, GBM and Vulkan at runtime with dlopen(), so
  # they never appear in DT_NEEDED and autoPatchelf would not add them to the
  # RUNPATH. List them as runtime dependencies so the apps can find them.
  runtimeDependencies = [
    libX11
    libdrm
    libgbm
    libGL
    libxcb
    libxkbcommon
    mesa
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

    # Each desktop file and unit references only the libraries it needs, so
    # replace what is present and then verify nothing still points to /usr/lib.
    for desktop in "$out/share/applications/"*.desktop; do
      substituteInPlace "$desktop" \
        --replace '/usr/lib/denial-apps/' "$out/lib/denial-apps/" \
        --replace '/usr/lib/vector5/' "$out/lib/vector5/"
    done

    for unit in "$out/lib/systemd/"{system,user}/*.service; do
      if [ -f "$unit" ]; then
        substituteInPlace "$unit" \
          --replace '/usr/lib/denial-apps/' "$out/lib/denial-apps/" \
          --replace '/usr/lib/vector5/' "$out/lib/vector5/"
      fi
    done

    if grep -REn --include='*.desktop' --include='*.service' \
         '/usr/lib/(denial-apps|vector5)/' "$out/share/applications" "$out/lib/systemd"; then
      echo "error: unrewritten /usr/lib references above" >&2
      exit 1
    fi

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
