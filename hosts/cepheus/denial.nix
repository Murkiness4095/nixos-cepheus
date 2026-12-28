{ config, ... }:
{
  programs.denial.enable = true;
  environment.etc."braun/imx481.toml".text = ''
    rotation = 90
  '';

  services.displayManager.autoLogin = {
    enable = true;
    user = config.cepheus.username;
  };
}
