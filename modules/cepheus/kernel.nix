{
  lib,
  cepheusLinux,
  pkgs,
  ...
}:
let
  configFiles = [
    "${cepheusLinux}/arch/arm64/configs/defconfig"
    "${cepheusLinux}/arch/arm64/configs/mobile.config"
    "${cepheusLinux}/arch/arm64/configs/qcom.config"
    "${cepheusLinux}/arch/arm64/configs/sm8150.config"
    "${cepheusLinux}/devices/cepheus/kernel.config"
  ];

  # CI checks initrd drivers at evaluation time, before Kconfig can run.
  readConfig =
    file:
    lib.listToAttrs (
      lib.concatMap (
        line:
        let
          enabled = lib.match "(CONFIG_[^=]+)=(.*)" line;
          disabled = lib.match "# (CONFIG_[^ ]+) is not set" line;
        in
        if enabled != null then
          [
            {
              name = lib.elemAt enabled 0;
              value = lib.elemAt enabled 1;
            }
          ]
        else
          lib.optional (disabled != null) {
            name = lib.elemAt disabled 0;
            value = "n";
          }
      ) (lib.splitString "\n" (builtins.readFile file))
    );
  requestedConfig = lib.foldl' (config: file: config // readConfig file) { } configFiles;
  kernelConfig = lib.filterAttrs (_: value: value == "y" || value == "m") requestedConfig;

  makefileLines = lib.splitString "\n" (builtins.readFile "${cepheusLinux}/Makefile");
  makefileField =
    name:
    lib.removePrefix "${name} = " (
      lib.findFirst (line: lib.hasPrefix "${name} = " line) "" makefileLines
    );
  branch = "${makefileField "VERSION"}.${makefileField "PATCHLEVEL"}";
  kernelVersion = "${branch}.${makefileField "SUBLEVEL"}${makefileField "EXTRAVERSION"}";
  localVersion = lib.removeSuffix "\"" (
    lib.removePrefix "\"" (requestedConfig.CONFIG_LOCALVERSION or "")
  );

  configfile = pkgs.stdenv.mkDerivation {
    pname = "cepheus-perpetua-config";
    version = kernelVersion;
    src = cepheusLinux;
    patches = [ ./patches/0008-sm8150-audio-card-and-slim-lifecycle.patch ];
    strictDeps = true;
    depsBuildBuild = [ pkgs.buildPackages.stdenv.cc ];
    nativeBuildInputs = with pkgs; [
      bc
      bison
      flex
      pahole
      perl
    ];
    env = {
      ARCH = "arm64";
      CROSS_COMPILE = pkgs.stdenv.cc.targetPrefix;
    };
    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      sh devices/config cepheus "$TMPDIR/cepheus-config" || {
        cat "$TMPDIR/cepheus-config/devices-config.log" >&2
        exit 1
      }
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      cp "$TMPDIR/cepheus-config/.config" "$out"
      runHook postInstall
    '';
  };

  cepheusKernel = pkgs.linuxManualConfig {
    version = kernelVersion;
    modDirVersion = kernelVersion + localVersion;
    src = cepheusLinux;
    kernelPatches = [
      {
        name = "fastrpc-cepheus-slpi-sid-window";
        patch = ./patches/0007-fastrpc-map-cepheus-slpi-sid-window.patch;
      }
      {
        name = "sm8150-audio-card-and-slim-lifecycle";
        patch = ./patches/0008-sm8150-audio-card-and-slim-lifecycle.patch;
      }
    ];
    inherit configfile;
    config = kernelConfig;
    features.efiBootStub = true;
    extraMeta.branch = branch;
  };
in
{
  boot.kernelPackages = pkgs.linuxPackagesFor cepheusKernel;
}
