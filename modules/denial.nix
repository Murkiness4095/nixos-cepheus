{ nix-packages }:
{
  config,
  lib,
  pkgs,
  ...
}:
{
  imports = [ nix-packages.nixosModules.denial ];

  config = lib.mkIf config.programs.denial.enable {
    programs.denial = {
      package = nix-packages.packages.${pkgs.stdenv.hostPlatform.system}.denial;
      ddc.enable = lib.mkDefault false;
    };
    environment.etc."denial/session.conf".text = lib.mkAfter ''
      DENIAL_SHELL_PROFILE=mobile
    '';
    services.libinput.enable = lib.mkDefault true;
    nix.settings = {
      extra-substituters = [ "https://nixos-cepheus.cachix.org" ];
      extra-trusted-public-keys = [
        "nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE="
      ];
    };
  };
}
