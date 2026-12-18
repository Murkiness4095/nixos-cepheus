{ denial-source }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  denialPkg = pkgs.callPackage ../packages/denial.nix { inherit denial-source; };
  useFcitx =
    pkgs.stdenv.hostPlatform.isAarch64
    && config.programs.denial.enable
    && config.i18n.inputMethod.enable
    && config.i18n.inputMethod.type == "fcitx5";
in
{
  imports = [ (denial-source + "/nix/module.nix") ];

  config = lib.mkIf config.programs.denial.enable {
    programs.denial = {
      package = lib.mkDefault denialPkg;
      ddc.enable = lib.mkDefault false;
    };
    environment.etc."denial/session.conf".text = lib.mkAfter (
      ''
        DENIAL_SHELL_PROFILE=mobile
      ''
      + lib.optionalString useFcitx ''
        export GTK_IM_MODULE=fcitx
        export QT_IM_MODULE=fcitx
        export XMODIFIERS=@im=fcitx
      ''
    );
    services.libinput.enable = lib.mkDefault true;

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
  };
}
