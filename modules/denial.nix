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
  noVkIcd = pkgs.writeText "denial-no-vk-icd.json" (
    builtins.toJSON {
      file_format_version = "1.0.0";
      ICD = {
        library_path = "/nonexistent.so";
        api_version = "1.3.0";
      };
    }
  );
  denialSettingsVk = pkgs.writeShellScript "denial-settings-vk" ''
    unset VK_DRIVER_FILES VK_ICD_FILENAMES
    exec ${config.programs.denial.package}/bin/denial-settings "$@"
  '';
  useFcitx =
    pkgs.stdenv.hostPlatform.isAarch64
    && config.programs.denial.enable
    && config.i18n.inputMethod.enable
    && config.i18n.inputMethod.type == "fcitx5";
in
{
  imports = [ (denial-source + "/nix/module.nix") ];

  config = lib.mkMerge [
    (lib.mkIf config.programs.denial.enable {
      programs.denial = {
        package = lib.mkDefault denialPkg;
        ddc.enable = lib.mkDefault false;
      };
      hardware.graphics.enable = lib.mkDefault true;
      services.libinput.enable = lib.mkDefault true;

      # Workaround for https://github.com/denialwm/denial/issues/455:
      # Stagecraft + Impeller Vulkan triggers a6xx GPU faults and SIGABRT on Adreno 640.
      # Mask Vulkan ICD for Denial only so it falls back to hardware Freedreno FD640 GLES 3.2.
      # Keep Vulkan unmasked for denial-settings, which requires Vulkan to create its surface.
      environment.etc."denial/session.conf".text = lib.mkAfter (
        ''
          DENIAL_SHELL_PROFILE=mobile
          export VK_DRIVER_FILES=${noVkIcd}
          export VK_ICD_FILENAMES=${noVkIcd}
          export DENIAL_SETTINGS_BINARY=${denialSettingsVk}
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
          ExecStart = "${config.i18n.inputMethod.package}/bin/fcitx5";
          Restart = "on-failure";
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
            command = "${config.programs.denial.package}/bin/denial-session --start-locked";
            user = config.services.displayManager.autoLogin.user;
          };
        };
      };
    })
  ];
}
