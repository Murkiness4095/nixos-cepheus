{
  config,
  lib,
  pkgs,
  ...
}:
let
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
in
{
  programs.denial.enable = true;
  hardware.graphics.enable = true;
  cepheus.audio.enable = true;

  # Workaround for https://github.com/denialwm/denial/issues/455:
  # Stagecraft + Impeller Vulkan triggers a6xx GPU faults and SIGABRT on Adreno 640.
  # Mask Vulkan ICD for Denial only so it falls back to hardware Freedreno FD640 GLES 3.2.
  # Keep Vulkan unmasked for denial-settings, which requires Vulkan to create its surface.
  environment.etc."denial/session.conf".text = lib.mkAfter ''
    export VK_DRIVER_FILES=${noVkIcd}
    export VK_ICD_FILENAMES=${noVkIcd}
    export DENIAL_SETTINGS_BINARY=${denialSettingsVk}
  '';

  services.greetd = {
    enable = true;
    settings = {
      initial_session = {
        command = "${config.programs.denial.package}/bin/denial-session --start-locked";
        user = config.cepheus.username;
      };
      default_session = {
        command = "${pkgs.tuigreet}/bin/tuigreet --time --remember";
        user = "greeter";
      };
    };
  };
}
