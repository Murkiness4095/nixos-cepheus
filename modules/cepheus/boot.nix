{
  config,
  lib,
  pkgs,
  ...
}:
{
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";

  fileSystems."/boot/efi" = {
    device = "/dev/disk/by-partlabel/${config.cepheus.espPartition}";
    fsType = "vfat";
    options = [ "umask=0077" ];
  };

  # The Mi 9 boots from UFS. The generic PC storage and TPM drivers are
  # absent, and this kernel handles ext2 through ext4.
  boot.initrd = {
    includeDefaultModules = false;
    systemd.tpm2.enable = false;
    availableKernelModules = {
      ext2 = lib.mkForce false;
      ufs_qcom = true;
      phy_qcom_qmp_ufs = true;
      ext4 = true;
      # Arm the hardware watchdog from the initrd as well, so a hang before
      # switch-root resets instead of waiting for a human. qcom_wdt rejects
      # 120s on this device; systemd then logs EINVAL and never pings it.
      qcom_wdt = true;
    };
    systemd.settings.Manager.RuntimeWatchdogSec = lib.mkDefault "30s";
  };

  # Early hangs on this port leave no journal on disk: /var/log is a bind
  # mount from the root partition and nothing is written before local-fs.
  # /persist is already mounted in stage 1 (x-initrd.mount), so keep a
  # snapshot of the initrd journal there. The last snapshot before a hang
  # shows how far boot got. Remove once the early-boot hang is fixed.
  boot.initrd.systemd.services.cepheus-initrd-journal = {
    wantedBy = [ "initrd.target" ];
    requires = [ "persist.mount" ];
    after = [ "persist.mount" ];
    serviceConfig = {
      Type = "simple";
      Restart = "always";
      RestartSec = 1;
      ExecStart = "/bin/sh -c 'while :; do /bin/journalctl -b -o short-monotonic --no-pager > /persist/initrd-journal.log 2>&1; /bin/sleep 3; done'";
    };
  };

  boot.supportedFilesystems = [
    "ext4"
    "vfat"
  ];

  # Failed boots leave a journal that ends at journald's first flush because
  # the default sync interval is five minutes. Keep the last seconds on disk
  # across a hard reset while the early-boot hang is being diagnosed.
  services.journald.settings.Journal.SyncIntervalSec = lib.mkDefault "1s";
  boot.loader.systemd-boot = {
    enable = true;
    editor = lib.mkDefault false;
    # The 512 MiB ESP also holds the original image and manual rescue entries.
    configurationLimit = lib.mkDefault 3;
    bootCounting = {
      enable = lib.mkDefault true;
      tries = lib.mkDefault 2;
    };
  };
  # Boot counting only works if a successful boot clears the counter.
  # Nothing pulls boot-complete.target in by default, so every boot of a
  # good generation counted as a failure and the entry was dropped after
  # `tries` reboots.
  #
  # Reaching multi-user is not enough: a generation whose session manager
  # never starts (hung setup unit, black screen) must stay counted as a
  # failure so the next reboot falls back to an older generation. Order the
  # target after greetd and let systemd-bless-boot check that it is active.
  systemd.targets.boot-complete = {
    enable = true;
    wantedBy = [ "default.target" ];
    after = lib.optional config.services.greetd.enable "greetd.service";
  };
  systemd.services.systemd-bless-boot.serviceConfig.ExecStartPre =
    lib.mkIf config.services.greetd.enable "${pkgs.systemd}/bin/systemctl --quiet is-active greetd.service";

  # qcom_wdt is available on this device. Ping it from PID 1 so a boot that
  # hangs in a D state resets instead of waiting for someone to hold the
  # power key; boot counting then demotes the failed entry on the next try.
  # 30s is the driver's default and the largest value known to arm here.
  systemd.settings.Manager.RuntimeWatchdogSec = lib.mkDefault "30s";

  system.preSwitchChecks.cepheus-esp = ''
    case "$2" in
      boot|switch)
        ${pkgs.util-linux}/bin/mountpoint -q /boot/efi || {
          echo 'Missing ESP at /boot/efi' >&2
          exit 1
        }
        # Hand-written entries must not share EFI/nixos with the bootloader's
        # garbage collector. The migration is conservative (copy, verify,
        # atomic rewrite, originals kept), so heal them instead of blocking
        # every rebuild on the same legacy entry.
        if ! ${pkgs.runtimeShell} ${./legacy-esp.sh} check /boot/efi; then
          echo 'Migrating legacy ESP entries to /EFI/cepheus-legacy...' >&2
          ${pkgs.runtimeShell} ${./legacy-esp.sh} migrate /boot/efi
          ${pkgs.runtimeShell} ${./legacy-esp.sh} check /boot/efi
        fi
        ;;
    esac
  '';
  boot.loader.efi.canTouchEfiVariables = false;
  boot.loader.efi.efiSysMountPoint = "/boot/efi";
  boot.loader.timeout = 3;

  hardware.deviceTree.name = "qcom/sm8150-xiaomi-cepheus.dtb";
  boot.kernelParams = [
    "console=tty0"
    "loglevel=7"
    "rootwait"
  ];
}
