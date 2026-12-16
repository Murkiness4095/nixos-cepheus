{
  description = "NixOS on the Xiaomi Mi 9 (cepheus, Qualcomm SM8150) with UEFI";

  inputs = {
    # Pinned to nixos-unstable@0e38b80e89954d74990f056730ca713b6d95cdd6
    nixpkgs.url = "tarball+https://github.com/NixOS/nixpkgs/archive/0e38b80e89954d74990f056730ca713b6d95cdd6.tar.gz";
    cepheus-linux = {
      # Pinned to qianxiao1234/cepheus-linux@c64a93adf665b1e66d33e7cca5dd458c563c9487
      url = "tarball+https://github.com/qianxiao1234/cepheus-linux/archive/c64a93adf665b1e66d33e7cca5dd458c563c9487.tar.gz";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;

      mkCepheus = extraModules:
        lib.nixosSystem {
          specialArgs = {
            cepheusLinux = inputs.cepheus-linux;
          };
          modules = [ ./hosts/cepheus ] ++ extraModules;
        };

      native = mkCepheus [ ];
      cross = native.extendModules {
        modules = [ ./hosts/cepheus/cross.nix ];
      };

      mkImage =
        { username ? "cepheus", password ? "cepheus" }:
        let
          cfg = cross.extendModules {
            modules = [
              {
                cepheus.username = username;
                cepheus.password = password;
              }
            ];
          };
        in
        {
          kernel = cfg.config.system.build.kernel;
          rootfs = cfg.config.system.build.cepheusRootfs;
          esp = cfg.config.system.build.cepheusEsp;
        };
    in
    {
      nixosConfigurations.cepheus = native;

      inherit mkImage;

      packages.${system} =
        let
          image = mkImage { };
        in
        {
          inherit (image) kernel rootfs esp;
          default = image.esp;
        };

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}

