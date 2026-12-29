{
  config,
  lib,
  pkgs,
  cepheusSupport,
  phonewave,
  ...
}:
let
  ucm = pkgs.callPackage ../../packages/alsa-ucm-cepheus.nix { inherit cepheusSupport; };
  callaudio = pkgs.callPackage ../../packages/callaudio.nix { inherit phonewave; };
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
    systemd.user.services.callaudio = lib.mkIf config.cepheus.wifi.enable {
      description = "Call audio: the sound card follows the modem's calls";
      wantedBy = [ "graphical-session.target" ];
      partOf = [ "graphical-session.target" ];
      after = [
        "pipewire.service"
        "wireplumber.service"
      ];
      wants = [ "wireplumber.service" ];
      environment.ALSA_CONFIG_UCM2 = "${ucm}";
      serviceConfig = {
        Type = "dbus";
        BusName = "org.callaudio";
        ExecStart = "${callaudio}/bin/callaudio";
        TimeoutStartSec = "infinity";
        Restart = "on-failure";
        RestartSec = 2;
      };
    };
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      pulse.enable = true;
      wireplumber = {
        enable = true;
        # The built-in sound card's Pro output has session priority 1500.
        extraConfig."51-cepheus-bluetooth-output"."monitor.bluez.rules" = [
          {
            matches = [ { "factory.name" = "api.bluez5.a2dp.sink"; } ];
            actions.update-props."priority.session" = 1600;
          }
        ];
      };
    };
  };
}
