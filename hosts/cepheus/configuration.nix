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
    system.stateVersion = "26.11";
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    networking.hostName = "cepheus";
    networking.networkmanager.enable = true;

    services.openssh = {
      enable = true;
      settings.PermitRootLogin = "no";
    };

    users.users.${config.cepheus.username} = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
      ];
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
