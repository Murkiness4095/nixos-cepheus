{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  patchelf,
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
  archives = map archive (builtins.attrNames (removeAttrs manifest.packages [ "calls-manager" ]));
  libraries = [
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
in
stdenv.mkDerivation {
  pname = "denial-mobile-apps";
  version = "2026.12.22";
  srcs = archives;
  dontUnpack = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    patchelf
    zstd
  ];
  buildInputs = libraries;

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

  # Rewriting Firefox's bundled libnspr4.so crashes it at startup.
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
    autoPatchelf "$out/lib/denial-apps" "$out/lib/vector5/vector5"

    firefox="$out/lib/vector5/firefox"
    for executable in firefox firefox-bin gfxtest; do
      patchelf --set-interpreter "$(< "$NIX_CC/nix-support/dynamic-linker")" "$firefox/$executable"
    done
    # The Firefox launcher locates firefox-bin from its own filename.
    wrapProgram "$firefox/firefox-bin" \
      --prefix LD_LIBRARY_PATH : "$firefox:${lib.makeLibraryPath libraries}"
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    mkdir -p "$TMPDIR/firefox-home/profile"
    HOME="$TMPDIR/firefox-home" FONTCONFIG_FILE="${fontconfig.out}/etc/fonts/fonts.conf" \
      MOZ_CRASHREPORTER_DISABLE=1 timeout 30 "$out/lib/vector5/firefox/firefox" \
      --headless --no-remote --profile "$TMPDIR/firefox-home/profile" \
      --screenshot "$TMPDIR/firefox.png" 'data:text/html,Vector5'
    test -s "$TMPDIR/firefox.png"
    runHook postInstallCheck
  '';

  meta = {
    description = "Official Denial Mobile phone applications";
    homepage = "https://github.com/denialwm/denial-apps";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
  };
}
