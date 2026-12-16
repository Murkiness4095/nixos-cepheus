{ inputs, self, ... }:
{
  systems = [ "aarch64-linux" ];

  flake.nixosConfigurations.cepheus = inputs.nixos-cepheus.nixosConfigurations.cepheus.extendModules {
    modules = [ self.nixosModules.node-cepheus ];
  };

  flake.nixosModules.node-cepheus = { config, lib, ... }: {
    # Import personal NixOS modules here, e.g. self.nixosModules.base.
    imports = [ ];

    cepheus.username = "cepheus";
    users.users.${config.cepheus.username}.initialPassword = lib.mkForce null;
    services.getty.autologinUser = lib.mkForce null;
    security.sudo.wheelNeedsPassword = lib.mkForce true;
    system.stateVersion = "26.11";
  };
}
