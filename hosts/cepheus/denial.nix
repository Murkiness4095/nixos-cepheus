{ config, ... }:
{
  programs.denial.enable = true;

  services.displayManager.autoLogin = {
    enable = true;
    user = config.cepheus.username;
  };
}
