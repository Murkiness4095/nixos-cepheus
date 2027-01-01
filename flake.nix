{
  description = "NixOS on the Xiaomi Mi 9 (cepheus, Qualcomm SM8150) with UEFI";

  # Lets device rebuilds use the project binary cache.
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
      url = "github:denialwm/denial/v0.7.15";
      flake = false;
    };
    denial-apps-source = {
      url = "github:Murkiness4095/denial-apps/94cce5eff8e896f953658a57723c122f7d213f1c";
      flake = false;
    };
    gpui-source = {
      url = "github:denialwm/gpui/559328586ce062d375fa6e79be13d8a8468b5ac4";
      flake = false;
    };
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    cepheus-linux = {
      url = "github:Murkiness4095/linux-perpetua/cfc33d9d3f070bf928baee1cfa77111dd56b914e";
      flake = false;
    };
    phonewave = {
      url = "github:denialwm/phonewave/0e793453f0e4241d845fc57aaf213355ba1504d4";
      flake = false;
    };
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      legacyEspFor =
        platform: nixpkgs.legacyPackages.${platform}.callPackage ./modules/cepheus/legacy-esp.nix { };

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
          fingerprintTest ? false,
          fingerprintRpmbWrites ? false,
          gapps ? false,
          username ? "cepheus",
          password ? "cepheus",
        }:
        let
          variants = {
            tty = if nativeTty then native else cross;
            denial = if gapps then denialGapps else denial;
          };
          variantConfig =
            variants.${variant}
              or (throw "mkImage: unknown variant '${variant}', expected one of ${lib.concatStringsSep ", " (lib.attrNames variants)}");
          cfg = variantConfig.extendModules {
            modules = [
              {
                cepheus.username = username;
                cepheus.password = password;
              }
              (lib.optionalAttrs fingerprintTest {
                cepheus.fingerprint.enable = fingerprintRpmbWrites;
                cepheus.rootfs.tmpfsRoot.enable = true;
                users.users.${username}.initialPassword = lib.mkForce null;
                services.openssh = {
                  authorizedKeysFiles = lib.mkForce [ "/persist/cepheus-fingerprint-test/authorized_keys" ];
                  settings.PasswordAuthentication = false;
                  settings.KbdInteractiveAuthentication = false;
                };
                boot.initrd.systemd.services.cepheus-initrd-journal.wantedBy = lib.mkForce [ ];
              })
            ];
          };
        in
        assert lib.assertMsg (!fingerprintTest || variant == "denial") "Fingerprint testing requires Denial";
        assert lib.assertMsg (!fingerprintRpmbWrites || fingerprintTest) "Fingerprint RPMB writes require the isolated fingerprint test image";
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

      mkPlan =
        {
          variant ? "tty",
          nativeTty ? false,
          fingerprintTest ? false,
          fingerprintRpmbWrites ? false,
          gapps ? false,
          username ? "cepheus",
          password ? "cepheus",
        }:
        let
          image = mkImage {
            inherit
              variant
              nativeTty
              fingerprintTest
              fingerprintRpmbWrites
              gapps
              username
              password
              ;
          };
          drivers = {
            autofs = "AUTOFS_FS";
            efivarfs = "EFIVAR_FS";
            ext4 = "EXT4_FS";
            phy_qcom_qmp_ufs = "PHY_QCOM_QMP_UFS";
            ufs_qcom = "SCSI_UFS_QCOM";
            # Armed from the initrd so a hung boot resets instead of waiting.
            qcom_wdt = "QCOM_WDT";
          };
          missing = builtins.filter (
            name: !(drivers ? ${name} && image.kernel.config ? ${"CONFIG_" + drivers.${name}})
          ) image.modulesClosure.rootModules;
          stages =
            image
            // lib.optionalAttrs (variant == "denial") {
              denial = denial.config.programs.denial.package;
            };
        in
        assert lib.assertMsg (
          image.kernel.config ? CONFIG_NETFILTER_XT_MATCH_PKTTYPE
        ) "The NixOS iptables firewall requires xt_pkttype";
        assert lib.assertMsg (
          missing == [ ]
        ) "Check Perpetua initrd drivers: ${lib.concatStringsSep ", " missing}";
        builtins.mapAttrs (
          name: drv:
          assert lib.assertMsg (drv.system == "aarch64-linux") "${name} requires ${drv.system}";
          {
            path = drv.outPath;
            target = "${drv.drvPath}^${drv.outputName}";
          }
        ) stages;
    in
    {
      nixosModules.cepheus = {
        imports = [ ./modules/cepheus ];
        _module.args = {
          cepheusLinux = inputs.cepheus-linux;
          cepheusSupport = inputs.cepheus-support;
          inherit (inputs) phonewave;
        };
      };
      nixosConfigurations.cepheus-base = base;
      nixosConfigurations.cepheus = native;
      nixosModules.droidloom = import ./modules/droidloom.nix;
      nixosModules.denial = import ./modules/denial.nix {
        inherit (inputs) denial-source phonewave;
        denialAppsSource = inputs.denial-apps-source;
        gpuiSource = inputs.gpui-source;
      };
      nixosConfigurations.cepheus-denial = denial;
      nixosConfigurations.cepheus-denial-gapps = denialGapps;
      packages.aarch64-linux.denial = denial.config.programs.denial.package;
      packages.aarch64-linux.dmail = base.pkgs.callPackage ./packages/dmail.nix {
        inherit (inputs) phonewave;
      };
      packages.aarch64-linux.screen-record = denial.pkgs.callPackage ./packages/screen-record.nix {
        inherit (inputs) phonewave;
      };
      packages.aarch64-linux.braun = denial.pkgs.callPackage ./packages/braun.nix {
        inherit (inputs) phonewave;
      };
      packages.aarch64-linux.calls-manager = denial.pkgs.callPackage ./packages/calls-manager.nix { };
      packages.aarch64-linux.denial-mobile-apps =
        nixpkgs.legacyPackages.aarch64-linux.callPackage ./packages/denial-mobile-apps.nix
          { };
      packages.aarch64-linux.droidloom = denial.config.programs.droidloom.package;
      packages.aarch64-linux.droidloom-gapps = denialGapps.config.programs.droidloom.package;
      packages.aarch64-linux.cepheus-legacy-esp = legacyEspFor "aarch64-linux";

      inherit mkImage mkPlan;

      packages.${system} =
        let
          image = mkImage { };
        in
        {
          inherit (image) kernel rootfs esp;
          cepheus-legacy-esp = legacyEspFor system;
          default = image.esp;
        };

      packages.aarch64-linux.cachix = nixpkgs.legacyPackages.aarch64-linux.cachix.bin;

      checks = lib.genAttrs [ system "aarch64-linux" ] (
        platform:
        let
          pkgs = nixpkgs.legacyPackages.${platform};
          legacyEsp = self.packages.${platform}.cepheus-legacy-esp;
        in
        {
          alsa-ucm = pkgs.callPackage ./packages/alsa-ucm-cepheus.nix {
            cepheusSupport = inputs.cepheus-support;
          };
          tmpfs-layout =
            assert import ./ci/test-tmpfs.nix { inherit native lib; };
            pkgs.runCommand "test-cepheus-tmpfs" { } "touch $out";
          fingerprint-isolation =
            assert import ./ci/test-fingerprint-isolation.nix { inherit denial lib; };
            pkgs.runCommand "test-cepheus-fingerprint-isolation" { } "touch $out";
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
                bash ${self}/ci/test-esp.sh ${lib.getExe legacyEsp}
                touch "$out"
              '';
        }
      );

      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;
    };
}
