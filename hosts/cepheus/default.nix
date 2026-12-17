{ lib, ... }:
{
  imports = [ ./hardware.nix ];

  system.stateVersion = lib.mkDefault "26.11";
  networking.hostName = lib.mkDefault "cepheus";
  networking.networkmanager.enable = lib.mkDefault true;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
}
