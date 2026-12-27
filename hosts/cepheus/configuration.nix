{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.cepheus = {
    username = lib.mkOption {
      type = lib.types.str;
      default = "cepheus";
      description = "Username of the primary image user.";
    };

    password = lib.mkOption {
      type = lib.types.str;
      default = "cepheus";
      description = "Initial password of the primary image user (testing only, stored in the Nix store).";
    };
  };

  config = {
    services.openssh = {
      enable = true;
      settings.PermitRootLogin = "no";
    };

    users.users.${config.cepheus.username} = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
      ]
      ++ lib.optional config.cepheus.wifi.enable "dmail";
      initialPassword = config.cepheus.password;
    };

    security.sudo.wheelNeedsPassword = false;

    services.getty.autologinUser = lib.mkIf (!config.services.greetd.enable) config.cepheus.username;
    programs.bash.interactiveShellInit = lib.mkAfter ''
      fastfetch
    '';

    environment.systemPackages = with pkgs; [
      fastfetch
      git
      vim
    ];

    time.timeZone = "Asia/Shanghai";
    console.keyMap = "us";
    documentation.enable = false;
  };
}
