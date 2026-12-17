{
  description = "Personal NixOS configuration for Xiaomi Mi 9";

  inputs.nixos-cepheus.url = "github:Murkiness4095/nixos-cepheus";

  outputs = { nixos-cepheus, ... }: {
    nixosConfigurations.cepheus = nixos-cepheus.nixosConfigurations.cepheus-base.extendModules {
      modules = [ ./configuration.nix ];
    };
  };
}
