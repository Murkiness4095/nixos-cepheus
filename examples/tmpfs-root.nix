# Import this file once on an existing ext4 installation. Change user to match
# the account and prepare its password hash as described in docs/configuration.md.
{ config, lib, ... }:
let
  user = "cepheus";
  storage = "/sysroot-storage";
  preservation = builtins.fetchTarball {
    url = "https://github.com/nix-community/preservation/archive/00be7f7dd1a11ae0605386f2272288de7cf33abe.tar.gz";
    sha256 = "sha256-s/A2rSO2Ndf8Y5yiouesnI/3Zkn9pmVGF2NxFxOUvx8=";
  };
in
{
  imports = [ "${preservation}/module.nix" ];

  cepheus.rootfs.tmpfsRoot = {
    enable = true;
    size = "25%";
    persistSystem = false;
    persistHome = false;
  };

  assertions = [
    {
      assertion = config.users.users.${user}.isNormalUser;
      message = "Set user in tmpfs-root.nix to an existing normal user.";
    }
  ];
  users.users.${user} = {
    # Do not reset the image account to its public password on every boot.
    initialPassword = lib.mkIf ((config.cepheus.username or null) == user) (lib.mkForce null);
    # Omit this line if the host already manages credentials declaratively.
    hashedPasswordFile = lib.mkDefault "${storage}/etc/cepheus-password.hash";
  };
  systemd.suppressedSystemUnits = [ "systemd-machine-id-commit.service" ];
  services.journald.settings.Journal.SystemMaxUse = "256M";

  preservation.enable = true;
  preservation.preserveAt.${storage} = {
    directories = [
      "/etc/nixos"
      "/etc/NetworkManager/system-connections"
      "/var/lib"
      "/var/log"
      {
        directory = "/root/.ssh";
        mode = "0700";
      }
    ];
    files = [
      {
        file = "/etc/machine-id";
        inInitrd = true;
      }
    ]
    ++ lib.concatMap (key: [
      {
        file = key.path;
        mode = "0600";
      }
      "${key.path}.pub"
    ]) (lib.filter (key: lib.hasPrefix "/etc/ssh/" key.path) config.services.openssh.hostKeys);

    users.${user}.directories = [
      {
        directory = ".ssh";
        mode = "0700";
      }
      ".config"
      ".local/share"
      ".local/state"
      "Documents"
      "Downloads"
      "Pictures"
      "DCIM"
      "Music"
      "Videos"
    ];
  };
}
