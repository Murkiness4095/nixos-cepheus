{
  description = "NixOS on the Xiaomi Mi 9 (cepheus, Qualcomm SM8150) with UEFI";

  inputs = {
    cepheus-support = {
      url = "github:Murkiness4095/linux-xiaomi-cepheus-uefi/5eb6480bd2a654e43b2d493aae0dbea2ca0b954e";
      flake = false;
    };
    nix-packages = {
      url = "github:Murkiness4095/nix-packages/edb0f604fc42e3f5a129f410a86432af0796aa70";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Pinned to nixos-unstable@0e38b80e89954d74990f056730ca713b6d95cdd6
    nixpkgs.url = "tarball+https://github.com/NixOS/nixpkgs/archive/0e38b80e89954d74990f056730ca713b6d95cdd6.tar.gz";
    cepheus-linux = {
      url = "tarball+https://github.com/Murkiness4095/cepheus-linux/archive/f3ef4c677ab8aefbafb350e3f5dffbd530459037.tar.gz";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;

      base = lib.nixosSystem {
        modules = [
          self.nixosModules.cepheus
          ./hosts/cepheus
        ];
      };
      native = base.extendModules {
        modules = [ ./hosts/cepheus/configuration.nix ];
      };
      denial = native.extendModules {
        modules = [
          self.nixosModules.denial
          ./hosts/cepheus/denial.nix
        ];
      };
      cross = native.extendModules {
        modules = [ ./hosts/cepheus/cross.nix ];
      };

      mkImage =
        {
          variant ? "tty",
          nativeTty ? false,
          username ? "cepheus",
          password ? "cepheus",
        }:
        let
          variants = {
            tty = if nativeTty then native else cross;
            inherit denial;
          };
          cfg = variants.${variant}.extendModules {
            modules = [
              {
                cepheus.username = username;
                cepheus.password = password;
              }
            ];
          };
        in
        {
          inherit (cfg.config.system.build)
            kernel
            modulesClosure
            initialRamdisk
            toplevel
            ;
          kernelModules = cfg.config.system.build.kernel.modules;
          rootfs = cfg.config.system.build.cepheusRootfs;
          esp = cfg.config.system.build.cepheusEsp;
        };
    in
    {
      nixosModules.cepheus = {
        imports = [ ./modules/cepheus ];
        _module.args = {
          cepheusLinux = inputs.cepheus-linux;
          cepheusSupport = inputs.cepheus-support;
        };
      };
      nixosConfigurations.cepheus-base = base;
      nixosConfigurations.cepheus = native;
      nixosModules.denial = import ./modules/denial.nix { inherit (inputs) nix-packages; };
      nixosConfigurations.cepheus-denial = denial;
      packages.aarch64-linux.denial = denial.config.programs.denial.package;

      inherit mkImage;

      packages.${system} =
        let
          image = mkImage { };
        in
        {
          inherit (image) kernel rootfs esp;
          default = image.esp;
        };

      checks = lib.genAttrs [ system "aarch64-linux" ] (
        platform:
        let
          pkgs = nixpkgs.legacyPackages.${platform};
        in
        {
          tmpfs-layout =
            assert import ./ci/test-tmpfs.nix { inherit native lib; };
            pkgs.runCommand "test-cepheus-tmpfs" { } "touch $out";
          esp-layout =
            pkgs.runCommand "test-cepheus-esp"
              {
                nativeBuildInputs = with pkgs; [
                  mtools
                  dosfstools
                  jq
                ];
              }
              ''
                bash ${self}/ci/test-esp.sh
                touch "$out"
              '';
        }
      );

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}
