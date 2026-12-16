{ config, pkgs, ... }:
{
  programs.denial.enable = true;
  hardware.graphics.enable = true;
  cepheus.audio.enable = true;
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
