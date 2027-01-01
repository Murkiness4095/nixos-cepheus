{ config, lib, pkgs, ... }:
let
  cfg = config.cepheus.fingerprint;
  phonewave-qseecom = pkgs.callPackage ../packages/phonewave-qseecom.nix { };
  fprintd = pkgs.callPackage ../packages/phonewave-fprintd.nix {
    inherit phonewave-qseecom;
    denial = config.programs.denial.package;
  };
  install = "${pkgs.coreutils}/bin/install";
  stageRuntime = pkgs.writeShellScript "stage-cepheus-fingerprint-runtime" ''
    set -e
    ${install} -Dm755 -t /run/phonewave-fingerprint/bin \
      ${fprintd.helper}/bin/presentation ${phonewave-qseecom}/bin/gfcep-worker
    ${install} -Dm444 ${sensorConfig} /run/phonewave-fingerprint/tail/fingerprint/sensor.conf
  '';
  sensorConfig = pkgs.writeText "cepheus-sensor.conf" ''
    [Sensor]
    Id=cepheus-goodix
    Name=Goodix Optical Fingerprint Sensor
    Templates=10
    Worker=gfcep
    Contact=presentation
    Presentation=cepheus-goodix
    Illumination=/dev/fp_illumination
    Warm=true
  '';
in
{
  options.cepheus.fingerprint.enable = lib.mkEnableOption ''
    the experimental Xiaomi Mi 9 fingerprint reader and hardware PIN in Denial.
    Both PIN enrollment and verification require authenticated RPMB writes, which
    persist across reboots. The stock persist partition remains read-only
  '';

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.programs.denial.enable && pkgs.stdenv.hostPlatform.isAarch64;
        message = "The Cepheus fingerprint reader requires native ARM64 Denial.";
      }
    ];

    services.fprintd = {
      enable = true;
      enablePam = false;
      package = fprintd;
    };

    users.groups.gatekeeper = { };
    users.users.${config.cepheus.username}.extraGroups = [ "gatekeeper" ];
    systemd.packages = [ phonewave-qseecom ];
    systemd.sockets.qseecom-gatekeeper = {
      wantedBy = [ "multi-user.target" ];
      bindsTo = [ "qseecom-secure-storage.service" ];
      after = [ "qseecom-secure-storage.service" ];
      conflicts = [ "shutdown.target" ];
      before = [ "shutdown.target" ];
      unitConfig.DefaultDependencies = false;
    };

    systemd.services.qseecom-secure-storage = {
      overrideStrategy = "asDropin";
      serviceConfig.ExecStart = [
        ""
        "${phonewave-qseecom}/bin/qseecom-secure-storage --authenticated-rpmb-with-readonly-persist"
      ];
    };

    fileSystems."/run/persist" = {
      device = "/dev/disk/by-partlabel/persist";
      fsType = "ext4";
      options = [ "noauto" "ro" "noload" ];
    };

    # LineageOS cepheus vendor.prop: centre (542, 2007), radius 87, native panel pixels.
    environment.etc."denial/fingerprint.json" = {
      mode = "0444";
      text = builtins.toJSON {
        sensor = "cepheus-goodix";
        output = "DSI-1";
        panel_name = "samsung,ea8076";
        panel_width = 1080;
        panel_height = 2340;
        x = 455;
        y = 1920;
        width = 174;
        height = 174;
        illumination_backend = "panel_fd";
        max_duration_ms = 3000;
        settle_ms = 0;
        # EA8076 FOD dim LUT from the stock f1mp and f1p2 panel device trees.
        dim_layer = [
          [ 0 255 ]
          [ 4 235 ]
          [ 8 234 ]
          [ 12 233 ]
          [ 13 232 ]
          [ 20 229 ]
          [ 24 227 ]
          [ 30 224 ]
          [ 68 208 ]
          [ 133 192 ]
          [ 218 176 ]
          [ 328 160 ]
          [ 486 144 ]
          [ 642 128 ]
          [ 832 112 ]
          [ 1043 96 ]
          [ 1267 80 ]
          [ 1500 64 ]
          [ 1770 48 ]
          [ 2000 36 ]
          [ 2047 33 ]
        ];
      };
    };

    systemd.services.fprintd = {
      bindsTo = [ "qseecom-gatekeeper.socket" ];
      after = [ "qseecom-gatekeeper.socket" ];
    };
    systemd.services.fprintd.serviceConfig = {
      RuntimeDirectory = "phonewave-fingerprint";
      RuntimeDirectoryMode = "0700";
      StateDirectory = "fprint phonewave-fingerprint";
      StateDirectoryMode = "0700";
      # UFF rejects hard-linked artifacts, including deduplicated store files.
      ExecStartPre = stageRuntime;
      ProtectHome = "tmpfs";
      BindReadOnlyPaths = [ "/run/user" ];
      DeviceAllow = [
        ""
        "/dev/qseecom_app rw"
        "/dev/tee_fp rw"
        "/dev/fp_illumination rw"
        "/dev/dma_heap/system rw"
        "char-input r"
      ];
      RestrictRealtime = false;
    };
  };
}
