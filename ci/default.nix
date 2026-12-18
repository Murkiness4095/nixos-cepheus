# CI entry point: builds the cepheus image with credentials from the
# environment so workflow_dispatch can override them.
let
  flake = builtins.getFlake (builtins.getEnv "FLAKE_DIR");
  envOr =
    name: fallback:
    let
      value = builtins.getEnv name;
    in
    if value == "" then fallback else value;
in
flake.mkImage {
  nativeTty = true;
  variant = envOr "CEPHEUS_VARIANT" "tty";
  gapps = envOr "CEPHEUS_GAPPS" "false" == "true";
  username = envOr "CEPHEUS_USERNAME" "cepheus";
  password = envOr "CEPHEUS_PASSWORD" "cepheus";
}
