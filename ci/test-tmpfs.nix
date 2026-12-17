{ native, lib }:
let
  check =
    settings:
    let
      cfg =
        (native.extendModules {
          modules = [ { cepheus.rootfs.tmpfsRoot = settings; } ];
        }).config;
      fs = cfg.fileSystems;
      enabled = settings.enable or false;
      storage = "/sysroot-storage";
      disk = if enabled then fs.${storage} else fs."/";
      manifest = lib.optionalString enabled storage + "/nix-path-registration";
      service = cfg.systemd.services.cepheus-register;
      bound =
        path: expected:
        if enabled && expected then
          fs.${path}.device == storage + path
          && fs.${path}.neededForBoot
          && builtins.elem storage fs.${path}.depends
          && builtins.elem "bind" fs.${path}.options
        else
          !(builtins.hasAttr path fs);
    in
    assert disk.fsType == "ext4" && disk.autoResize;
    assert disk.device == "/dev/disk/by-partlabel/${cfg.cepheus.rootPartition}";
    assert (fs ? ${storage}) == enabled;
    assert
      !enabled
      || (
        disk.neededForBoot
        && fs."/".fsType == "tmpfs"
        && builtins.elem "size=${settings.size or "25%"}" fs."/".options
      );
    assert bound "/nix" true;
    assert bound "/home" (settings.persistHome or true);
    assert bound "/etc" (settings.persistSystem or true);
    assert bound "/var/lib" (settings.persistSystem or true);
    assert service.unitConfig.ConditionPathExists == manifest;
    assert lib.hasInfix "--load-db < ${manifest}" service.script;
    assert lib.hasInfix "rm ${manifest}" service.script;
    true;
in
builtins.all check [
  { }
  { enable = true; }
  {
    enable = true;
    persistHome = false;
  }
  {
    enable = true;
    persistSystem = false;
  }
  {
    enable = true;
    persistSystem = false;
    persistHome = false;
    size = "1G";
  }
]
