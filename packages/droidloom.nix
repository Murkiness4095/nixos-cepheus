# Prebuilt Droidloom pacman packages for aarch64, linked against Nix libraries.
#
# Mirrors upstream packaging/nixos/package.nix from denialwm/droidloom, adapted
# for the published aarch64 archives (upstream release.json only tracks x86_64).
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  coreutils,
  libarchive,
  libdrm,
  libgbm,
  libgcc,
  libxkbcommon,
  pipewire,
  systemd,
  vulkan-loader,
  wayland,
  # Google apps (Play Store and Play services).
  gapps ? false,
}:
let
  release = {
    base = {
      version = "0.1.0-49";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-base-0.1.0-49-aarch64.pkg.tar.zst";
      hash = "sha256:40712a6eb1bcc451c8c4bdd2ca5b2951f845d041c4746a4bb2a07b3259b49473";
    };
    gapps = {
      version = "4.9.20260513-49";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-gapps-4.9.20260513-49-aarch64.pkg.tar.zst";
      hash = "sha256:6c696d176776df9f0e726da087d27869e52c6748d437dcfc26452a91eaf0d688";
    };
    image = {
      version = "0.1.0-67";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-image-0.1.0-67-aarch64.pkg.tar.zst";
      hash = "sha256:f46a4769777d5cbc054943c967d529a130fa60838c87a4543e67b09aa7418a8b";
    };
    runtime = {
      version = "0.1.0-67";
      url = "https://github.com/denialwm/droidloom/releases/download/packages/droidloom-runtime-0.1.0-67-aarch64.pkg.tar.zst";
      hash = "sha256:92ffbc8b40ce49325ca662097b038c0c1c4a340a9867835eee7c18265f7f9559";
    };
  };

  fetch = name: fetchurl { inherit (release.${name}) url hash; };

  # Changes far less often than the rest, so each version is stored once.
  base = stdenv.mkDerivation {
    pname = "droidloom-base";
    inherit (release.base) version;
    src = fetch "base";
    nativeBuildInputs = [ libarchive ];
    dontUnpack = true;
    dontFixup = true;
    installPhase = ''
      mkdir $out
      bsdtar -xf $src -C $out --strip-components=1 usr
    '';
  };
in
stdenv.mkDerivation {
  pname = if gapps then "droidloom-gapps" else "droidloom";
  inherit (release.runtime) version;
  srcs = map fetch (
    [
      "runtime"
      "image"
    ]
    ++ lib.optional gapps "gapps"
  );
  nativeBuildInputs = [
    libarchive
    autoPatchelfHook
  ];
  buildInputs = [
    libdrm
    libgbm
    libgcc
    libxkbcommon
    pipewire
    wayland
  ];
  # Opened dynamically while running.
  runtimeDependencies = [
    vulkan-loader
  ];
  dontUnpack = true;
  # Android's binaries are prebuilt and must not be patched or stripped.
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;
  dontAutoPatchelf = true;
  installPhase = ''
    runHook preInstall
    mkdir $out
    for archive in $srcs; do
      bsdtar -xf $archive -C $out --strip-components=1 usr
    done
    rm -rf $out/share/libalpm
    ln -s ${base}/lib/droidloom/images/images/*.img $out/lib/droidloom/images/images/
    # Unit Exec lines hard-code /usr/bin paths: systemctl and env live outside
    # the package, everything else is one of our own binaries.
    sed -i "s|/usr/bin/systemctl|${systemd}/bin/systemctl|g; s|/usr/bin/env|${coreutils}/bin/env|g; s|/usr/bin/|$out/bin/|g" \
      $out/lib/systemd/*/*.service
    runHook postInstall
  '';
  postFixup = ''
    autoPatchelf $out/bin $out/lib/droidloom/droidloom-package-helper
  '';
  meta = {
    description = "Android applications in native Wayland windows (prebuilt aarch64)";
    homepage = "https://github.com/denialwm/droidloom";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
    mainProgram = "droidloomctl";
  };
}
