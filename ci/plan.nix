# CI glue: translate the workflow environment into arguments for the pure
# `mkPlan` flake output. Everything below this boundary is pure.
let
  flake = builtins.getFlake (toString ./..);
  envOr =
    name: fallback:
    let
      value = builtins.getEnv name;
    in
    if value == "" then fallback else value;
in
flake.mkPlan {
  nativeTty = true;
  tmpfsRoot = envOr "CEPHEUS_TMPFS_ROOT" "false" == "true";
  variant = envOr "CEPHEUS_VARIANT" "tty";
  gapps = envOr "CEPHEUS_GAPPS" "false" == "true";
  username = envOr "CEPHEUS_USERNAME" "cepheus";
  password = envOr "CEPHEUS_PASSWORD" "cepheus";
}
