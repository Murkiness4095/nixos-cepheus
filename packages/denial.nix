{
  denial-source,
  lib,
  pkgs,
  system ? pkgs.stdenv.hostPlatform.system,
  ...
}:
let
  version = "0.7.4";
  assets = {
    x86_64-linux = {
      arch = "x86_64";
      shell = "68d51f57a3dd1a4b93096c74c0bc61ebad178e3f347c4d99402160c6c07c7377";
      engine = "3b49fda510183595d8f5e86ee029d07c9f8ec81a8bfd1102bc3283511f6bdd18";
    };
    aarch64-linux = {
      arch = "aarch64";
      shell = "4dc16e8a764ba9da2ac5b2d04704772a0efd4432d738baebc3bd4e95ba1af6bc";
      engine = "32c1d5379403121b6f91d2621056ed8ac2b8332dcd4386350596f1d455ae13b4";
    };
  };
in
lib.optionalAttrs (builtins.hasAttr system assets) (
  let
    source = /. + builtins.unsafeDiscardStringContext denial-source.outPath;
    asset = assets.${system};
    release =
      name: sha256:
      pkgs.fetchurl {
        url = "https://github.com/denialwm/denial/releases/download/v${version}/${name}-1-${asset.arch}.pkg.tar.zst";
        inherit sha256;
      };
    shell = release "denial-${version}" asset.shell;
    engine = release "denial-flutter-engine-1.${version}" asset.engine;
    compositor = (pkgs.callPackage (source + "/nix/compositor.nix") {
      src = lib.fileset.toSource {
        root = source;
        fileset = lib.fileset.unions (
          map (name: source + "/${name}") [
            "compositor"
            "protocol"
            "packaging/arch/denial-portals.conf"
            "packaging/arch/denial.portal"
            "packages/denial_flutter_sdk/assets/cursors/bibata_modern_ice"
          ]
        );
      };
      inherit version;
      buildIdentity = version;
    }).overrideAttrs (old: {
      meta = (old.meta or { }) // {
        platforms = [ "x86_64-linux" "aarch64-linux" ];
      };
    });
  in
  pkgs.stdenv.mkDerivation {
    pname = "denial";
    inherit version;
    dontUnpack = true;
    nativeBuildInputs = with pkgs; [
      autoPatchelfHook
      makeWrapper
      zstd
    ];
    buildInputs = with pkgs; [
      cairo
      fontconfig
      gdk-pixbuf
      glib
      gtk3
      harfbuzz
      libepoxy
      libGL
      libglvnd
      libxkbcommon
      mesa
      pango
      polkit
      stdenv.cc.cc.lib
      vulkan-loader
      wayland
      wayland-protocols
    ];
    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      mkdir -p stage-shell stage-engine
      tar --zstd -xf ${shell} -C stage-shell
      tar --zstd -xf ${engine} -C stage-engine
      cp -a stage-shell/usr/* "$out/"
      cp -a stage-engine/usr/* "$out/"
      rm -f "$out/bin/deniald" "$out/bin/denial-portal"
      for program in deniald denialctl denial-portal; do
        install -m755 "${compositor}/bin/$program" "$out/bin/$program"
      done
      if [ -d "${compositor}/share" ]; then
        cp -a "${compositor}/share/." "$out/share/"
        chmod -R u+w "$out/share"
      fi
      wrapProgram "$out/bin/deniald" \
        --set-default DENIAL_FLUTTER_BUNDLE "$out/lib/denial/flutter" \
        --set-default DENIAL_SETTINGS_BINARY "$out/lib/denial-apps/settings" \
        --set-default DENIAL_POLKIT_AGENT_BINARY "$out/lib/denial-apps/polkit" \
        --set-default DENIAL_PORTAL_BINARY "$out/bin/denial-portal"
      wrapProgram "$out/bin/denial-portal" \
        --add-flags "--dialog $out/lib/denial-apps/polkit"
      for application in settings polkit; do
        wrapProgram "$out/lib/denial-apps/$application" \
        --unset VK_DRIVER_FILES \
        --unset VK_ICD_FILENAMES \
        --prefix LD_LIBRARY_PATH : ${
          lib.makeLibraryPath [
            pkgs.fontconfig
            pkgs.vulkan-loader
            pkgs.wayland
          ]
        }
      done
      wrapProgram "$out/bin/denial-session" \
        --prefix PATH : ${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.systemd
            pkgs.xwayland
          ]
        }
      runHook postInstall
    '';

    dontStrip = true;
    dontPatchELF = true;
    dontAutoPatchelf = true;
    passthru.providedSessions = [ "denial" ];
    passthru.nixosModule = denial-source + "/nix/module.nix";
    postFixup = ''
      autoPatchelf "$out/lib/denial" "$out/lib/denial-apps"
    '';
    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      test -x "$out/bin/deniald"
      test -x "$out/bin/denial-settings"
      test -x "$out/bin/denial-polkit-agent"
      "$out/bin/denial-portal" --help
      test -s "$out/lib/denial/flutter/lib/libflutter_engine.so"
      test -s "$out/lib/denial/flutter/lib/libapp.so"
      test -s "$out/lib/denial/flutter/data/icudtl.dat"
      runHook postInstallCheck
    '';
    meta = {
      description = "Flutter-native Wayland compositor";
      homepage = "https://github.com/denialwm/denial";
      license = lib.licenses.gpl3Plus;
      sourceProvenance = with lib.sourceTypes; [
        fromSource
        binaryNativeCode
      ];
      mainProgram = "denial-session";
      maintainers = [ ];
    };
  }
)
