# Resolve every stage before compiling anything. Keep the exact output name
# because the kernel image and its modules share one derivation.
let
  image = import ./.;
  flake = builtins.getFlake (builtins.getEnv "FLAKE_DIR");
  lib = flake.inputs.nixpkgs.lib;
  drivers = {
    autofs = "AUTOFS_FS";
    efivarfs = "EFIVAR_FS";
    ext4 = "EXT4_FS";
    phy_qcom_qmp_ufs = "PHY_QCOM_QMP_UFS";
    ufs_qcom = "SCSI_UFS_QCOM";
    # Armed from the initrd so a hung boot resets instead of waiting.
    qcom_wdt = "QCOM_WDT";
  };
  missing = builtins.filter (
    name: !(drivers ? ${name} && image.kernel.config ? ${"CONFIG_" + drivers.${name}})
  ) image.modulesClosure.rootModules;
  stages =
    image
    // lib.optionalAttrs (builtins.getEnv "CEPHEUS_VARIANT" == "denial") {
      denial = flake.packages.aarch64-linux.denial;
    };
in
assert lib.assertMsg (
  image.kernel.config ? CONFIG_NETFILTER_XT_MATCH_PKTTYPE
) "The NixOS iptables firewall requires xt_pkttype";
assert lib.assertMsg (
  missing == [ ]
) "Check initrd drivers against cepheus.config: ${lib.concatStringsSep ", " missing}";
builtins.mapAttrs (
  name: drv:
  assert lib.assertMsg (drv.system == "aarch64-linux") "${name} requires ${drv.system}";
  {
    path = drv.outPath;
    target = "${drv.drvPath}^${drv.outputName}";
  }
) stages
