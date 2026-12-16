{ config, lib, pkgs, ... }:
{
  system.stateVersion = "26.11";

  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";
  boot.loader.timeout = 3;

  networking.hostName = "cepheus";
  networking.networkmanager.enable = true;

  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "no";
  };

  users.users.${config.cepheus.username} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" ];
    initialPassword = config.cepheus.password;
  };

  security.sudo.wheelNeedsPassword = false;

  services.getty.autologinUser = config.cepheus.username;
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
}

