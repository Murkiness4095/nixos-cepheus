# Unique per attempt, so yesterday's successful push cannot mask a broken token.
let
  flake = builtins.getFlake (builtins.getEnv "FLAKE_DIR");
  pkgs = flake.inputs.nixpkgs.legacyPackages.aarch64-linux;
  id = builtins.getEnv "GITHUB_RUN_ID" + "-" + builtins.getEnv "GITHUB_RUN_ATTEMPT";
in
pkgs.runCommand "cepheus-cache-test-${id}" { } "echo ${id} > $out"
