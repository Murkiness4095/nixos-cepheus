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
  options.cepheus.audio.enable = lib.mkEnableOption "experimental Cepheus ALSA UCM and PipeWire";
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
