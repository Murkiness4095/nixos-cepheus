# Cepheus defaults on top of Denial's upstream NixOS module.
#
# `programs.denial.enable` stays the switch. This module bundles the Adreno 640
# Vulkan workaround, mobile shell profile, optional fcitx5 integration, and
# greetd auto-login when `services.displayManager.autoLogin.enable` is set.
{ denial-source }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  denialPkg = pkgs.callPackage ../packages/denial.nix { inherit denial-source; };
  denialMobileApps = pkgs.callPackage ../packages/denial-mobile-apps.nix { };
  noVkIcd = pkgs.writeText "denial-no-vk-icd.json" (
    builtins.toJSON {
      file_format_version = "1.0.0";
      ICD = {
        library_path = "/nonexistent.so";
        api_version = "1.3.0";
      };
    }
  );
  useFcitx =
    pkgs.stdenv.hostPlatform.isAarch64
    && config.programs.denial.enable
    && config.i18n.inputMethod.enable
    && config.i18n.inputMethod.type == "fcitx5";
  fcitx5WaylandImInit = pkgs.writeShellScript "fcitx5-waylandim-init" ''
        conf_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5/conf"
        conf_file="$conf_dir/waylandim.conf"
        if [ ! -e "$conf_file" ]; then
          ${pkgs.coreutils}/bin/mkdir -p "$conf_dir"
          ${pkgs.coreutils}/bin/cat > "$conf_file" <<'EOF'
    DetectApplication=True
    PreferKeyEvent=True
    PersistentVirtualKeyboard=True
    EOF
        fi
  '';
  droidloomImeSetup = pkgs.writeShellScript "droidloom-ime-setup" ''
    set -eu
    ${config.programs.droidloom.package}/bin/droidloomctl wait >/dev/null 2>&1 || true
    adb_bin="${pkgs.android-tools}/bin/adb"
    target="10.177.0.2:5555"
    for _ in $(${pkgs.coreutils}/bin/seq 1 30); do
      if "$adb_bin" -s "$target" get-state >/dev/null 2>&1; then
        break
      fi
      "$adb_bin" connect "$target" >/dev/null 2>&1 || true
      ${pkgs.coreutils}/bin/sleep 1
    done
    "$adb_bin" -s "$target" shell '
      set -e
      cmd package disable-user --user 0 com.android.inputmethod.latin >/dev/null 2>&1 || true
      cmd input_method ime enable com.android.droidloom.ime/.HostInputMethod >/dev/null 2>&1 || true
      cmd input_method ime set com.android.droidloom.ime/.HostInputMethod >/dev/null 2>&1 || true
      cmd settings put secure show_ime_with_hard_keyboard 1 >/dev/null 2>&1 || true
    ' || true
  '';
in
{
  imports = [
    (denial-source + "/nix/module.nix")
    ./droidloom.nix
  ];

  config = lib.mkMerge [
    (lib.mkIf config.programs.denial.enable {
      programs.denial = {
        package = lib.mkDefault denialPkg;
        ddc.enable = lib.mkDefault false;
      };
      programs.droidloom.enable = lib.mkDefault true;
      hardware.graphics.enable = lib.mkDefault true;
      services.libinput.enable = lib.mkDefault true;
      environment.systemPackages = [ denialMobileApps ];
      systemd.packages = [ denialMobileApps ];

      i18n.inputMethod = lib.mkIf pkgs.stdenv.hostPlatform.isAarch64 {
        enable = lib.mkDefault true;
        type = lib.mkDefault "fcitx5";
        fcitx5 = {
          waylandFrontend = lib.mkDefault true;
          addons = lib.mkDefault (
            with pkgs;
            [
              fcitx5-rime
              fcitx5-gtk
              libsForQt5.fcitx5-qt
            ]
          );
        };
      };

      # Workaround for https://github.com/denialwm/denial/issues/455:
      # Stagecraft + Impeller Vulkan triggers a6xx GPU faults and SIGABRT on Adreno 640.
      # Mask Vulkan ICD for Denial only so it falls back to hardware Freedreno FD640 GLES 3.2.
      # packages/denial.nix unsets VK_DRIVER_FILES/VK_ICD_FILENAMES on denial-apps/*
      # so Settings (and Polkit) keep Vulkan regardless of launch path.
      environment.etc."denial/session.conf".text = lib.mkAfter (
        ''
          DENIAL_SHELL_PROFILE=mobile
          export VK_DRIVER_FILES=${noVkIcd}
          export VK_ICD_FILENAMES=${noVkIcd}
        ''
        + lib.optionalString useFcitx ''
          export GTK_IM_MODULE=fcitx
          export QT_IM_MODULE=fcitx
          export XMODIFIERS=@im=fcitx
        ''
      );

      systemd.user.services.fcitx5 = lib.mkIf useFcitx {
        description = "Fcitx5 input method for Denial";
        wantedBy = [ "denial-session.target" ];
        partOf = [ "denial-session.target" ];
        serviceConfig = {
          ExecStartPre = fcitx5WaylandImInit;
          ExecStart = "${config.i18n.inputMethod.package}/bin/fcitx5 --replace";
          Restart = "on-failure";
        };
      };

      # Ensure Droidloom's Android IME bridge is active even if the container's
      # boot-time droidloom-ime-setup raced or was skipped on first boot.
      systemd.user.services.droidloom-ime-setup =
        lib.mkIf (config.programs.droidloom.enable && useFcitx)
          {
            description = "Configure Droidloom Android host IME bridge";
            after = [ "droidloom.service" ];
            partOf = [ "droidloom.service" ];
            wantedBy = [ "droidloom.service" ];
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = droidloomImeSetup;
            };
          };

      assertions = [
        {
          assertion = !config.programs.denial.engine.buildFromSource;
          message = "The nixos-cepheus Denial package uses the release Flutter engine.";
        }
        {
          assertion = !config.programs.denial.plugins.enable;
          message = "The nixos-cepheus Denial module does not yet provide the plugin manager.";
        }
      ];
    })

    (lib.mkIf (config.programs.denial.enable && config.services.displayManager.autoLogin.enable) {
      services.greetd = {
        enable = lib.mkDefault true;
        settings = {
          default_session = {
            command = "${pkgs.tuigreet}/bin/tuigreet --time --remember";
            user = "greeter";
          };
          initial_session = {
            # A warm reboot can bring the DSI connector up substantially later
            # than greetd. Give DRM enough time before denial-session resolves
            # the card, otherwise it exits with "no usable DRM card".
            command = "${pkgs.writeShellScript "cepheus-denial-session" ''
              export DENIAL_DISPLAY_WAIT=120
              exec ${config.programs.denial.package}/bin/denial-session --start-locked "$@"
            ''} --start-locked";
            user = config.services.displayManager.autoLogin.user;
          };
        };
      };
    })
  ];
}
