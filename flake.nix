{
  description = "NixOS on the Xiaomi Mi 9 (cepheus, Qualcomm SM8150) with UEFI";

  # Lets a device rebuild pull kernel and Denial closures from the project
  # cache without configuring substituters by hand first.
  nixConfig = {
    extra-substituters = [ "https://nixos-cepheus.cachix.org" ];
    extra-trusted-public-keys = [
      "nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE="
    ];
  };

  inputs = {
    cepheus-support = {
      url = "github:Murkiness4095/linux-xiaomi-cepheus-uefi/main";
      flake = false;
    };
    denial-source = {
      url = "github:denialwm/denial/v0.7.4";
      flake = false;
    };
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    cepheus-linux = {
      url = "github:Murkiness4095/cepheus-linux/main";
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
      denialGapps = denial.extendModules {
        modules = [
          {
            programs.droidloom.gapps = true;
          }
        ];
      };
      cross = native.extendModules {
        modules = [ ./hosts/cepheus/cross.nix ];
      };

      mkImage =
        {
          variant ? "tty",
          nativeTty ? false,
          gapps ? false,
          username ? "cepheus",
          password ? "cepheus",
        }:
        let
          variants = {
            tty = if nativeTty then native else cross;
            denial = if gapps then denialGapps else denial;
            "denial-gapps" = denialGapps;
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
      nixosModules.droidloom = import ./modules/droidloom.nix;
      nixosModules.denial = import ./modules/denial.nix { inherit (inputs) denial-source; };
      nixosConfigurations.cepheus-denial = denial;
      nixosConfigurations.cepheus-denial-gapps = denialGapps;
      packages.aarch64-linux.denial = denial.config.programs.denial.package;
      packages.aarch64-linux.droidloom = denial.config.programs.droidloom.package;
      packages.aarch64-linux.droidloom-gapps = denialGapps.config.programs.droidloom.package;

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
