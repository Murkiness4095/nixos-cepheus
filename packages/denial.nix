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
      # Fix OSK + fcitx5 in Droidloom (https://github.com/denialwm/denial/issues/436):
      # bypass fcitx for plain keyboard-* layouts, modifiers, Ctrl/Alt shortcuts,
      # and non-character control keys when not composing; stamp shell-originated
      # handed-back keys with InputTime::now() so Android does not drop them as stale.
      patches = (old.patches or [ ]) ++ [
        ./denial/denial-0.7.4-osk-fcitx-fix.patch
      ];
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
      # The Arch packages keep /etc outside usr/, so the copies above dropped
      # the output template and session fallbacks shipped there.
      if [ -d stage-shell/etc ]; then
        cp -a stage-shell/etc "$out/"
      fi
      rm -f "$out/bin/deniald" "$out/bin/denial-portal"
      for program in deniald denialctl denial-portal; do
        install -m755 "${compositor}/bin/$program" "$out/bin/$program"
      done
      if [ -d "${compositor}/share" ]; then
        cp -a "${compositor}/share/." "$out/share/"
        chmod -R u+w "$out/share"
      fi
      # Units belong in lib/systemd; drop any duplicate the compositor share
      # may have contributed so the /etc/systemd/user links stay unambiguous.
      rm -rf "$out/share/systemd"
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
      # The Arch binary packages keep /etc outside the usr/ tree copied above
      # and hardcode /usr paths in their integration files. Mirror the fixups
      # upstream nix/package.nix performs so the packaged fallbacks work.
      substituteInPlace "$out/lib/systemd/system/denial-protect@.service" \
        --replace-fail '/usr/lib/denial/denial-protect-session' "$out/lib/denial/denial-protect-session"
      substituteInPlace "$out/lib/systemd/user/denial-polkit-agent.service" \
        --replace-fail '/usr/bin/denial-polkit-agent' "$out/bin/denial-polkit-agent"
      substituteInPlace "$out/lib/systemd/user/denial-portal.service" \
        --replace-fail 'ExecStart=/usr/bin/denial-portal' "ExecStart=$out/bin/denial-portal"
      substituteInPlace "$out/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service" \
        --replace-fail '/usr/bin/denial-portal' "$out/bin/denial-portal"
      substituteInPlace "$out/share/wayland-sessions/denial.desktop" \
        --replace-fail '/usr/bin/denial-session' "$out/bin/denial-session"
      substituteInPlace "$out/share/applications/org.denialwm.Settings.desktop" \
        --replace-fail '/usr/lib/denial-apps/settings' "$out/lib/denial-apps/settings"
      substituteInPlace "$out/share/applications/org.denialwm.Welcome.desktop" \
        --replace-fail '/usr/lib/denial-apps/settings' "$out/lib/denial-apps/settings"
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
      test -f "$out/etc/denial/outputs.conf"
      ! grep -rIl --fixed-strings '/usr/bin/denial' \
        "$out/lib/systemd/user" "$out/share/dbus-1" "$out/share/wayland-sessions"
      ! grep -rIl --fixed-strings '/usr/lib/denial-apps' "$out/share/applications"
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
