# Public binary cache for this project's kernel and Denial closures.
#
# Flake rebuilds read the same settings from nixConfig; this keeps ordinary Nix
# commands on the running system using the cache as well.
{
  nix.settings = {
    extra-substituters = [ "https://nixos-cepheus.cachix.org" ];
    extra-trusted-public-keys = [
      "nixos-cepheus.cachix.org-1:8Z01xtGR5mKaLCgQO64CetT/YeY4fesbwwx4qYNRUIE="
    ];
  };
}
