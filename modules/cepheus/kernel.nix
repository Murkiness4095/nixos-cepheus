{
  lib,
  cepheusLinux,
  pkgs,
  ...
}:
let
  configfile = "${cepheusLinux}/cepheus/cepheus.config";
  cepheusConfigLines = lib.splitString "\n" (builtins.readFile configfile);

  # The SLPI firmware addresses FastRPC buffers through the compute-bank SID
  # window. SM8150's SMMU translates the full address, so the driver has to
  # map that window instead of relying on the SMMU truncating the SID bits.
  kernelSrc = pkgs.applyPatches {
    name = "cepheus-linux-patched";
    src = cepheusLinux;
    patches = [
      ./patches/0001-fastrpc-map-the-DSP-SID-window.patch
      ./patches/0006-ath10k-use-cepheus-modem-board-data.patch
    ];
  };

  # Same parse as nixpkgs' internal readConfig, passed explicitly so
  # linuxManualConfig does not have to import from a derivation just to learn
  # CONFIG_* values (the config file itself is still used by the build).
  kernelConfig = lib.listToAttrs (
    lib.concatMap (
      line:
      let
        match = lib.match "(CONFIG_[^=]+)=([ym])" line;
      in
      lib.optional (match != null) {
        name = lib.elemAt match 0;
        value = lib.elemAt match 1;
      }
    ) cepheusConfigLines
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
    src = kernelSrc;
    inherit configfile;
    config = kernelConfig;
    features = {
      efiBootStub = true;
    };
    extraMeta.branch = "${makefileField "VERSION"}.${makefileField "PATCHLEVEL"}";
  };
in
{
  boot.kernelPackages = pkgs.linuxPackagesFor cepheusKernel;
}
