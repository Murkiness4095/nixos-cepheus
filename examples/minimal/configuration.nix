{ config, lib, ... }:
{
  # Match the account on the installed image. Set its password before rebooting.
  cepheus.username = "cepheus";
  users.users.${config.cepheus.username}.initialPassword = lib.mkForce null;
  services.getty.autologinUser = lib.mkForce null;
  security.sudo.wheelNeedsPassword = lib.mkForce true;

  # Add personal packages and services here. Keep the installation's state version.
  system.stateVersion = "26.11";
}
