{ inputs, self, ... }:
{
  systems = [ "aarch64-linux" ];

  flake.nixosConfigurations.cepheus =
    inputs.nixos-cepheus.nixosConfigurations.cepheus-base.extendModules
      {
        modules = [ self.nixosModules.node-cepheus ];
      };

  flake.nixosModules.node-cepheus = {
    # Optional on an existing installation. The default keeps /etc, /var/lib and /home.
    # cepheus.rootfs.tmpfsRoot.enable = true;
    # boot.loader.systemd-boot.configurationLimit = 3;

    # Use the existing account name and set its password before switching.
    users.users.cepheus = {
      isNormalUser = true;
      extraGroups = [
        "wheel"
        "networkmanager"
      ];
    };
    services.openssh = {
      enable = true;
      settings.PermitRootLogin = "no";
    };
    system.stateVersion = "26.11";
  };
}
