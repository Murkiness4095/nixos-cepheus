{ config, lib, ... }:
let
  cfg = config.cepheus.rootfs.tmpfsRoot;
  storage = "/sysroot-storage";
  disk = {
    device = "/dev/disk/by-partlabel/${config.cepheus.rootPartition}";
    fsType = "ext4";
  };
in
{
  options.cepheus.rootfs.tmpfsRoot = {
    enable = lib.mkEnableOption "an opt-in tmpfs root backed by the existing ext4 partition";
    persistHome = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Bind the entire existing /home from ext4. Disabled for selective
        persistence: /home then lives on the tmpfs root, and the caller
        chooses individual user directories through preservation or similar.
        Set true to retain the behavior of the initial tmpfs implementation.
      '';
    };
    size = lib.mkOption {
      type = lib.types.str;
      default = "25%";
      description = "Maximum tmpfs root size; memory is allocated on demand.";
    };
  };

  config.fileSystems =
    if !cfg.enable then
      { "/" = disk; }
    else
      {
        "/" = {
          device = "none";
          fsType = "tmpfs";
          autoResize = false;
          options = [
            "size=${cfg.size}"
            "mode=755"
          ];
        };
        ${storage} = disk // {
          neededForBoot = true;
          options = [ "noatime" ];
        };
      }
      //
        lib.genAttrs
          (
            [
              "/nix"
              "/persist"
              "/boot"
            ]
            ++ lib.optional cfg.persistHome "/home"
          )
          (mount: {
            device = "${storage}${mount}";
            fsType = "none";
            options = [ "bind" ];
            neededForBoot = true;
            depends = [ storage ];
          });
}
