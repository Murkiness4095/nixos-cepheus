{
  writeShellApplication,
  coreutils,
  diffutils,
  gnused,
}:
writeShellApplication {
  name = "cepheus-legacy-esp";
  runtimeInputs = [
    coreutils
    diffutils
    gnused
  ];
  inheritPath = false;
  text = builtins.readFile ./legacy-esp.sh;
}
