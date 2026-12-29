# Cepheus defaults on top of Denial's upstream NixOS module.
#
# `programs.denial.enable` stays the switch. This module bundles the Adreno 640
# Vulkan workaround, mobile shell profile, optional fcitx5 integration, and
# greetd auto-login when `services.displayManager.autoLogin.enable` is set.
{
  denial-source,
  denialAppsSource,
  gpuiSource,
  phonewave,
}:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  denialPkg = pkgs.callPackage ../packages/denial.nix {
    inherit denial-source denialAppsSource gpuiSource;
  };
  denialMobileApps = pkgs.callPackage ../packages/denial-mobile-apps.nix { };
  braun = pkgs.callPackage ../packages/braun.nix { inherit phonewave; };
  screenRecord = pkgs.callPackage ../packages/screen-record.nix { inherit phonewave; };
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
  fcitx5ProfileInit = pkgs.writeShellScript "fcitx5-profile-init" ''
    set -eu
    conf_dir="''${XDG_CONFIG_HOME:-$HOME/.config}/fcitx5"
    profile="$conf_dir/profile"
    ${pkgs.coreutils}/bin/mkdir -p "$conf_dir"
    if [ ! -e "$profile" ]; then
      ${pkgs.coreutils}/bin/cat > "$profile" <<'EOF'
    [Groups/0]
    Name=默认
    Default Layout=us
    DefaultIM=rime

    [Groups/0/Items/0]
    Name=rime
    Layout=

    [Groups/0/Items/1]
    Name=keyboard-us
    Layout=

    [GroupOrder]
    0=默认
    EOF
    else
      ${pkgs.gnused}/bin/sed -i 's/^DefaultIM=.*/DefaultIM=rime/' "$profile"
      if ! ${pkgs.gnugrep}/bin/grep -Fqx 'DefaultIM=rime' "$profile"; then
        ${pkgs.gnused}/bin/sed -i '/^Default Layout=/a DefaultIM=rime' "$profile"
      fi
    fi
    if ! ${pkgs.gnugrep}/bin/grep -Fqx 'Name=keyboard-us' "$profile"; then
      item=$(${pkgs.gawk}/bin/awk '
        /^\[Groups\/0\/Items\/[0-9]+\]$/ {
          n=$0
          sub(/.*Items\//, "", n)
          sub(/\].*/, "", n)
          if (n >= item) item = n + 1
        }
        END { print item + 0 }
      ' "$profile")
      tmp="$profile.new"
      ${pkgs.gawk}/bin/awk -v item="$item" '
        !inserted && /^\[GroupOrder\]$/ {
          print "[Groups/0/Items/" item "]"
          print "Name=keyboard-us"
          print "Layout="
          print ""
          inserted = 1
        }
        { print }
        END {
          if (!inserted) {
            print ""
            print "[Groups/0/Items/" item "]"
            print "Name=keyboard-us"
            print "Layout="
          }
        }
      ' "$profile" > "$tmp"
      ${pkgs.coreutils}/bin/mv "$tmp" "$profile"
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
      environment.systemPackages = [
        braun
        denialMobileApps
        screenRecord
      ];
      systemd.packages = [
        braun
        denialMobileApps
      ];
      services.dbus.packages = [ braun ];
      users.groups.braun = { };
      users.users.braun = {
        isSystemUser = true;
        group = "braun";
      };

      i18n.inputMethod = lib.mkIf pkgs.stdenv.hostPlatform.isAarch64 {
        enable = lib.mkDefault true;
        type = lib.mkDefault "fcitx5";
        fcitx5 = {
          waylandFrontend = lib.mkDefault true;
          settings.inputMethod = lib.mkDefault {
            "Groups/0" = {
              Name = "Default";
              "Default Layout" = "us";
              DefaultIM = "rime";
            };
            "Groups/0/Items/0" = {
              Name = "rime";
              Layout = "";
            };
            "Groups/0/Items/1" = {
              Name = "keyboard-us";
              Layout = "";
            };
            GroupOrder = {
              "0" = "Default";
            };
          };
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
      environment.variables = lib.mkIf useFcitx {
        GTK_IM_MODULE = "fcitx";
        QT_IM_MODULE = "fcitx";
        XMODIFIERS = "@im=fcitx";
        SDL_IM_MODULE = "fcitx";
      };

      # Workaround for https://github.com/denialwm/denial/issues/455:
      # Stagecraft + Impeller Vulkan triggers a6xx GPU faults and SIGABRT on Adreno 640.
      # Use Denial's compositor-only switch so app launches still discover
      # Turnip. The GLES fallback in the mobile apps can lose text and icons.
      environment.etc."denial/session.conf".text = lib.mkAfter (
        ''
          DENIAL_SHELL_PROFILE=mobile
          export DENIAL_NO_VULKAN=1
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
        environment = {
          GTK_IM_MODULE = "fcitx";
          QT_IM_MODULE = "fcitx";
          XMODIFIERS = "@im=fcitx";
          SDL_IM_MODULE = "fcitx";
        };
        serviceConfig = {
          ExecStartPre = [
            fcitx5WaylandImInit
            fcitx5ProfileInit
          ];
          ExecStart = "${config.i18n.inputMethod.package}/bin/fcitx5 --replace";
          Restart = "on-failure";
        };
      };

      systemd.user.services.droidloom = lib.mkIf (config.programs.droidloom.enable && useFcitx) {
        environment = {
          GTK_IM_MODULE = "fcitx";
          QT_IM_MODULE = "fcitx";
          XMODIFIERS = "@im=fcitx";
          SDL_IM_MODULE = "fcitx";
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
