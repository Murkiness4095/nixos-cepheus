{ lib, ... }:
{
  nixpkgs.buildPlatform = lib.mkDefault "x86_64-linux";
}

