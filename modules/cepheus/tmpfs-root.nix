{ config, lib, ... }:
let
  cfg = config.cepheus.rootfs.tmpfsRoot;
  storage = "/sysroot-storage";
  disk = {
    device = "/dev/disk/by-partlabel/${config.cepheus.rootPartition}";
    fsType = "ext4";
    autoResize = true;
  };
  # Keep account databases together so passwd can replace files atomically.
  persistent = [
    "/nix"
  ]
  ++ lib.optionals cfg.persistSystem [
    "/etc"
    "/var/lib"
  ]
  ++ lib.optional cfg.persistHome "/home";
in
{
  options.cepheus.rootfs.tmpfsRoot = {
    enable = lib.mkEnableOption "a volatile root backed by the cepheus ext4 partition";
    size = lib.mkOption {
      type = lib.types.strMatching "[1-9][0-9]*[kKmMgG%]?";
      default = "25%";
      description = "Maximum tmpfs size, allocated on demand.";
    };
    persistSystem = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Bind /etc and /var/lib from ext4. Disable when managing system state separately.";
    };
    persistHome = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Bind the existing /home from ext4 instead of using a volatile home.";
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
          options = [
            "mode=755"
            "size=${cfg.size}"
          ];
        };
        ${storage} = disk // {
          neededForBoot = true;
        };
      }
      // lib.genAttrs persistent (path: {
        device = "${storage}${path}";
        fsType = "none";
        options = [ "bind" ];
        neededForBoot = true;
        depends = [ storage ];
      });
}
