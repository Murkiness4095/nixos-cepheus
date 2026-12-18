# Droidloom NixOS module for cepheus (aarch64 prebuilt packages).
#
# Mirrors upstream packaging/nixos/module.nix from denialwm/droidloom, omitting
# the NVIDIA-only dma-heap helper since Adreno 640 renders natively via msm.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.droidloom;
  package = cfg.package;
in
{
  options.programs.droidloom = {
    enable = lib.mkEnableOption "Droidloom, Android applications in native Wayland windows";
    gapps = lib.mkEnableOption "Google apps (Play Store and Play services), chosen before Android first starts";
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../packages/droidloom.nix { inherit (cfg) gapps; };
      defaultText = lib.literalExpression "pkgs.callPackage ../packages/droidloom.nix { inherit (cfg) gapps; }";
      description = "The Droidloom package to install.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      package
      pkgs.android-tools
      pkgs.e2fsprogs
      pkgs.iproute2
      pkgs.iptables
      pkgs.nftables
    ];
    systemd.packages = [ package ];
    services.udev.packages = [ package ];
    security.polkit.enable = lib.mkDefault true;
    services.pipewire.enable = lib.mkDefault true;

    # Droidloom expects fixed /usr paths on every distribution.
    systemd.mounts = [
      {
        what = "${package}/lib/droidloom";
        where = "/usr/lib/droidloom";
        type = "none";
        options = "bind,ro";
        wantedBy = [ "local-fs.target" ];
        # Keep files alive for an already-running Android cell across switches.
        mountConfig.LazyUnmount = true;
      }
    ];

    systemd.tmpfiles.rules = [
      "L+ /usr/share/droidloom - - - - ${package}/share/droidloom"
    ]
    ++ map (name: "L+ /usr/bin/${name} - - - - ${package}/bin/${name}") [
      "droidloom-applications"
      "droidloom-supervisor"
      "droidloom-wayland"
      "droidloomctl"
    ];

    # Do not auto-enable for every user session (e.g. greeter).
    systemd.user.services.droidloom = {
      enableDefaultPath = false;
      restartIfChanged = false;
    };

    systemd.services.droidloomd = {
      path = [ "/run/current-system/sw" ];
      restartIfChanged = false;
    };
  };
}
