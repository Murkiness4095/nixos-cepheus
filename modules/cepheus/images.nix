{
  config,
  lib,
  pkgs,
  ...
}:
let
  native = pkgs.buildPackages;

  makeExt4FS = import (pkgs.path + "/nixos/lib/make-ext4-fs.nix");

  rootfs = makeExt4FS {
    pkgs = native;
    inherit lib;
    storePaths = [ config.system.build.toplevel ];
    volumeLabel = "cepheus-root";
    populateImageCommands = ''
      mkdir -p files/etc files/boot/efi files/var
    '';
    inherit (native)
      e2fsprogs
      libfaketime
      perl
      fakeroot
      zstd
      ;
  };

  systemdBoot = "${config.systemd.package}/lib/systemd/boot/efi/systemd-bootaa64.efi";

  loaderConf = pkgs.writeText "loader.conf" ''
    default nixos.conf
    timeout ${toString config.boot.loader.timeout}
    editor no
  '';

  esp = native.runCommand "cepheus-esp.img" {
    nativeBuildInputs = with native; [
      mtools
      dosfstools
      jq
    ];
    bootspec = "${config.system.build.toplevel}/boot.json";
    inherit systemdBoot loaderConf;
    inherit (config.cepheus) espSize rootPartition;
  } (builtins.readFile ./make-esp.sh);
in
{
  system.build.cepheusRootfs = rootfs;
  system.build.cepheusEsp = esp;

  # make-ext4-fs leaves a store manifest for the first boot, as in sd-image.nix.
  systemd.services.cepheus-register = {
    description = "Register the image closure and initial NixOS generation";
    unitConfig = {
      DefaultDependencies = false;
      ConditionPathExists = "/nix-path-registration";
    };
    wantedBy = [ "sysinit.target" ];
    before = [
      "sysinit.target"
      "shutdown.target"
      "nix-daemon.socket"
      "nix-daemon.service"
    ];
    after = [ "local-fs.target" ];
    conflicts = [ "shutdown.target" ];
    restartIfChanged = false;
    serviceConfig.Type = "oneshot";
    script = ''
      ${config.nix.package.out}/bin/nix-store --load-db < /nix-path-registration
      touch /etc/NIXOS
      ${config.nix.package.out}/bin/nix-env -p /nix/var/nix/profiles/system --set /run/current-system
      rm /nix-path-registration
    '';
  };
}
