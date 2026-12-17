{
  lib,
  cepheusLinux,
  pkgs,
  ...
}:
let
  # The upstream path is local to its author. Supply firmware in the initrd.
  cepheusConfigLines = lib.splitString "\n" (
    builtins.readFile "${cepheusLinux}/cepheus/cepheus.config"
  );

  cepheusConfigText = lib.concatStringsSep "\n" (
    map (
      line:
      if lib.hasPrefix "CONFIG_EXTRA_FIRMWARE=" line then
        "CONFIG_EXTRA_FIRMWARE=\"\""
      # NixOS uses this match in both IPv4 and IPv6 firewall chains.
      else if line == "# CONFIG_NETFILTER_XT_MATCH_PKTTYPE is not set" then
        "CONFIG_NETFILTER_XT_MATCH_PKTTYPE=m"
      else
        line
    ) (builtins.filter (line: !(lib.hasPrefix "CONFIG_EXTRA_FIRMWARE_DIR=" line)) cepheusConfigLines)
  );

  cepheusConfig = pkgs.buildPackages.writeText "cepheus-kernel.config" cepheusConfigText;

  # linuxManualConfig only reads configfile at eval time when it is a path.
  # Ours is a derivation, so parse it the same way build.nix's readConfig does
  # and pass the result explicitly; otherwise it assumes CONFIG_MODULES is off,
  # the kernel gets no `modules` output, and the modules tree falls back to
  # `out` and fails in depmod with "Bad version passed .".
  cepheusConfigAttrs = lib.listToAttrs (
    lib.concatMap (
      line:
      let
        match = lib.match "(CONFIG_[^=]+)=([ym])" line;
      in
      lib.optional (match != null) {
        name = lib.elemAt match 0;
        value = lib.elemAt match 1;
      }
    ) (lib.splitString "\n" cepheusConfigText)
  );

  # The kernel source carries its own version, so bumping cepheus-linux only
  # requires updating the pinned input URL and lock file.
  makefileLines = lib.splitString "\n" (builtins.readFile "${cepheusLinux}/Makefile");
  makefileField =
    name:
    lib.removePrefix "${name} = " (
      lib.findFirst (line: lib.hasPrefix "${name} = " line) "" makefileLines
    );

  kernelVersion = lib.concatStrings [
    (makefileField "VERSION")
    "."
    (makefileField "PATCHLEVEL")
    "."
    (makefileField "SUBLEVEL")
    (makefileField "EXTRAVERSION")
  ];

  # CONFIG_LOCALVERSION is the "-sm8150" suffix in `uname -r`. LOCALVERSION_AUTO
  # appends nothing when building from a tarball without a .git directory.
  localVersion =
    let
      prefix = "CONFIG_LOCALVERSION=";
      line = lib.findFirst (line: lib.hasPrefix prefix line) null cepheusConfigLines;
    in
    if line == null then
      ""
    else
      lib.removeSuffix "\"" (lib.removePrefix "\"" (lib.removePrefix prefix line));

  cepheusKernel = pkgs.linuxManualConfig {
    version = kernelVersion;
    modDirVersion = kernelVersion + localVersion;
    src = cepheusLinux;
    kernelPatches = [
      {
        name = "cepheus-firmware-paths";
        patch = ./firmware-paths.patch;
      }
      {
        name = "cepheus-ufs-power";
        patch = ./ufs-power.patch;
      }
      {
        # Match fts521/fts.h so GPIO122 is pulled up while the controller is active.
        name = "cepheus-fts-pinctrl";
        patch = ./fts-pinctrl.patch;
      }
      {
        name = "cepheus-fts-release";
        patch = ./fts-release.patch;
      }
      {
        # qcom_pdm_add_domain already registers tms/servreg for every domain.
        name = "cepheus-pd-mapper";
        patch = ./pd-mapper.patch;
      }
    ];
    configfile = cepheusConfig;
    config = cepheusConfigAttrs;
    features = {
      efiBootStub = true;
    };
    extraMeta.branch = "${makefileField "VERSION"}.${makefileField "PATCHLEVEL"}";
  };
in
{
  boot.kernelPackages = pkgs.linuxPackagesFor cepheusKernel;
}
