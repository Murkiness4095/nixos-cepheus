{
  config,
  lib,
  pkgs,
  cepheusSupport,
  ...
}:
let
  ucm = pkgs.callPackage ../../packages/alsa-ucm-cepheus.nix { inherit cepheusSupport; };
in
{
  options.cepheus.audio.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Enable Cepheus ALSA UCM and PipeWire audio configuration.";
  };
  config = lib.mkIf config.cepheus.audio.enable {
    environment.sessionVariables.ALSA_CONFIG_UCM2 = "${ucm}";
    systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = "${ucm}";
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      wireplumber.enable = true;
    };
  };
}
