{
  # Use the existing account name and set its password before switching.
  users.users.cepheus = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
  };
  services.openssh = {
    enable = true;
    settings.PermitRootLogin = "no";
  };
  system.stateVersion = "26.11";
}
