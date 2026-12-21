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
  setup = pkgs.writeShellScript "droidloom-setup" ''
    set -eu
    uid="$(${pkgs.coreutils}/bin/id -u ${lib.escapeShellArg cfg.user})"
    ${package}/lib/droidloom/droidloom-package-helper setup --uid "$uid"

    cell=/etc/droidloom/cell.json
    addon=/usr/lib/droidloom/addons/gapps
    data="$(${pkgs.jq}/bin/jq -r '.data_dir' "$cell")"
    if [ -d "$addon" ] && [ -e "$data/data/.droidloom-gapps.json" ] \
      && [ "$(${pkgs.jq}/bin/jq -r '.gapps_dir // empty' "$cell")" != "$addon" ]; then
      ${pkgs.jq}/bin/jq --arg addon "$addon" '.gapps_dir = $addon' "$cell" > "$cell.tmp"
      ${pkgs.coreutils}/bin/cat "$cell.tmp" > "$cell"
      ${pkgs.coreutils}/bin/rm -f "$cell.tmp"
    fi
  '';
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
    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default =
        config.cepheus.username or
        (let
          normalUsers = lib.filterAttrs (_: user: user.isNormalUser or false) config.users.users;
        in
        if normalUsers == { } then null else lib.head (lib.attrNames normalUsers));
      description = "Desktop user that owns the Android cell. Defaults to cepheus.username, then the first normal user.";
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

    assertions = [
      {
        assertion = cfg.user == null || config.users.users ? ${cfg.user};
        message = "programs.droidloom.user must name a declared user.";
      }
    ];

    # Droidloom's first-run setup writes /etc/droidloom, which is lost on this
    # port's tmpfs root. Run it as root before the daemon instead of leaving
    # the user in a Polkit password dialog that has no on-screen keyboard.
    # It must not gate greetd: a slow or failed Android-cell setup would then
    # leave the phone without any desktop at all.
    systemd.services.droidloom-setup = lib.mkIf (cfg.user != null) {
      description = "Configure Droidloom for the desktop user";
      wantedBy = [ "multi-user.target" ];
      before = [ "droidloomd.service" ];
      after = [ "usr-lib-droidloom.mount" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = setup;
        TimeoutStartSec = "5min";
      };
    };

    # setup regenerates the rule for droidloomd only. Keep an equivalent rule
    # declaratively, and allow the app's own setup request without a prompt.
    security.polkit.extraConfig = lib.mkIf (cfg.user != null) ''
      polkit.addRule(function(action, subject) {
        if (subject.user !== "${cfg.user}") return;
        if (action.id === "org.freedesktop.systemd1.manage-units" &&
            action.lookup("unit") === "droidloomd.service" &&
            (action.lookup("verb") === "start" || action.lookup("verb") === "stop"))
          return polkit.Result.YES;
        if (action.id === "org.droidloom.setup")
          return polkit.Result.YES;
      });
    '';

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
      # Denial Settings decides whether Droidloom is installed by checking
      # this Arch-style path for the user unit; on NixOS the unit lives in
      # /etc/systemd/user. Without it the Android page says "Droidloom is
      # not installed" even while the cell is running.
      "L+ /usr/lib/systemd/user/droidloom.service - - - - ${package}/lib/systemd/user/droidloom.service"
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

    # droidloom-ime-setup runs adb connect without its own timeout and the
    # packaged unit inherits TimeoutStartSec=infinity. When the Android cell is
    # not running, that can hold a nixos-rebuild switch open forever.
    systemd.user.services.droidloom-ime-setup.serviceConfig.TimeoutStartSec = "30s";

    systemd.services.droidloomd = {
      wantedBy = [ "multi-user.target" ];
      path = [ "/run/current-system/sw" ];
      restartIfChanged = false;
    };
  };
}
