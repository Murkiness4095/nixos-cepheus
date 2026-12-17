{
  lib,
  cepheusLinux,
  pkgs,
  ...
}:
let
  configfile = "${cepheusLinux}/cepheus/cepheus.config";
  cepheusConfigLines = lib.splitString "\n" (builtins.readFile configfile);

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
    inherit configfile;
    kernelPatches = [
      {
        name = "fts-enable-irq";
        patch = ./fts-enable-irq.patch;
      }
    ];
    # Let linuxManualConfig parse the store path. The flake source is already available.
    allowImportFromDerivation = true;
    features = {
      efiBootStub = true;
    };
    extraMeta.branch = "${makefileField "VERSION"}.${makefileField "PATCHLEVEL"}";
  };
in
{
  boot.kernelPackages = pkgs.linuxPackagesFor cepheusKernel;
}
