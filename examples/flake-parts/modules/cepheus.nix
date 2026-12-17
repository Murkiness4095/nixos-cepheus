{ inputs, self, ... }:
{
  systems = [ "aarch64-linux" ];

  flake.nixosConfigurations.cepheus =
    inputs.nixos-cepheus.nixosConfigurations.cepheus-base.extendModules
      {
        modules = [ self.nixosModules.node-cepheus ];
      };

  flake.nixosModules.node-cepheus = {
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
  };
}
