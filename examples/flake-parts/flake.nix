{
  description = "Personal Xiaomi Mi 9 configuration using flake-parts";

  inputs = {
    nixos-cepheus.url = "github:Murkiness4095/nixos-cepheus";
    flake-parts.url = "github:hercules-ci/flake-parts/ea2630b7470978622c7689a1ff75d2b389175399";
    flake-parts.inputs.nixpkgs-lib.follows = "nixos-cepheus/nixpkgs";
    import-tree.url = "github:vic/import-tree/eb1b52eaecc57f7c136d07ae8a93e724dfecac46";
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
