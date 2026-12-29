{
  config,
  lib,
  pkgs,
  phonewave,
  ...
}:
let
  dmail = pkgs.callPackage ../../packages/dmail.nix { inherit phonewave; };
  denialUser =
    if (config.programs.denial.enable or false) && config.services.greetd.enable then
      config.services.greetd.settings.initial_session.user or null
    else
      null;
  mount = "/run/cepheus/modem";
  # Both the kernel and tqftpserv follow this link at runtime.
  firmware =
    pkgs.buildPackages.runCommand "cepheus-modem-link"
      {
        passthru.compressFirmware = false;
      }
      ''
        mkdir -p "$out/lib/firmware"
        ln -s ${mount}/image "$out/lib/firmware/mpss"
        for file in gfcep.mdt gfcep.b0{0,1,2,3,4,5,6,7}; do
          ln -s "${mount}/image/$file" "$out/lib/firmware/$file"
        done
      '';
  helper = command: {
    partOf = [ "cepheus-wifi.service" ];
    serviceConfig = {
      Type = "exec";
      ExecStart = command;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      Restart = "on-failure";
    };
  };
  dependencies = [
    "run-cepheus-modem.mount"
    "cepheus-rmtfs.service"
    "cepheus-tqftp.service"
  ];
in
{
  options.cepheus.wifi.enable = lib.mkEnableOption "Mi 9 Wi-Fi using the on-device modem firmware";

  config = lib.mkIf config.cepheus.wifi.enable {
    # The IPCRTR channel has an OF modalias on Cepheus, while qrtr_smd
    # advertises rpmsg:IPCRTR. Load the transport before starting the modem.
    boot.kernelModules = [ "qrtr_smd" ];
    hardware.firmware = [ firmware ];
    networking.modemmanager.enable = false;
    services.resolved.enable = true;
    services.geoclue2.enable = true;
    environment.etc."geoclue/conf.d/90-dmail.conf".source = "${dmail}/share/dmail/geoclue.conf";
    environment.etc."geoclue/conf.d/91-dmail-wifi.conf".source = "/run/dmail/geoclue-wifi.conf";
    users.groups.dmail.members = lib.optional (
      denialUser != null && (config.users.users.${denialUser}.isNormalUser or false)
    ) denialUser;
    environment.systemPackages = [ dmail ];
    services.dbus.packages = [ dmail ];
    systemd.packages = [ dmail ];
    systemd.services.dmail = {
      wantedBy = [ "multi-user.target" ];
      after = [ "cepheus-wifi.service" ];
      requires = [ "cepheus-wifi.service" ];
      partOf = [ "cepheus-wifi.service" ];
      path = [ pkgs.curl ];
    };
    environment.etc."dmail/device.toml".text = ''
      [data]
      ipa_netdev = "rmnet_ipa0"
      # DPM names the SM8150 IPA v4.1 endpoints from the modem's perspective.
      dpm = { ep_type = "embedded", iface = 1, rx = 2, tx = 11 }
      qmap = "v4"
      dl_datagrams = 16
      dl_datagram_size = 8192
      mtu_max = 1492

      [ims]
      manufacturer = "Xiaomi"
      model = "MI 9"
      build = "RKQ1.200826.002"
      release = "11"
      sdk = "30"
      device = "cepheus"
    '';
    systemd.mounts = [
      {
        what = "/dev/disk/by-partlabel/modem";
        where = mount;
        type = "vfat";
        options = "ro,nodev,nosuid,noexec,umask=0077";
        unitConfig.JobTimeoutSec = "20s";
      }
    ];

    # Keep modem writes in memory. Never persist changes to the EFS partitions.
    systemd.services.cepheus-rmtfs = helper "${pkgs.rmtfs}/bin/rmtfs -r -P";
    systemd.services.cepheus-tqftp = helper "${pkgs.tqftpserv}/bin/tqftpserv";
    systemd.services.cepheus-wifi = {
      description = "Start the Mi 9 modem for WCN3990 Wi-Fi";
      wantedBy = [ "multi-user.target" ];
      requires = dependencies;
      after = dependencies;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        TimeoutStartSec = "30s";
        RuntimeDirectory = "cepheus-wifi";
      };
      script = ''
        set -eu
        test "$(tr -d '\0' </proc/device-tree/model)" = 'Xiaomi Mi 9'
        cd ${config.hardware.firmware}/lib/firmware/mpss
        test -s modem.mdt && test -s wlanmdsp.mbn || exit 1
        for part in fsc fsg modemst1 modemst2; do
          test -b /dev/disk/by-partlabel/"$part"
        done
        for r in /sys/class/remoteproc/remoteproc*; do
          [[ $(cat "$r/name") == modem ]] || continue
          test "$(cat "$r/state")" = offline
          until test -c /dev/qcom_rmtfs_mem1 && ls -d /sys/bus/auxiliary/devices/qcom_common.pd-mapper.*/driver >/dev/null 2>&1; do
            sleep 0.25
          done
          echo "$r" > /run/cepheus-wifi/processor
          cat "$r/firmware" > /run/cepheus-wifi/original
          printf %s mpss/modem.mdt > "$r/firmware"
          printf start > "$r/state"
          exit 0
        done
        echo 'Modem remote processor unavailable' >&2
        exit 1
      '';
      postStop = ''
        cd /run/cepheus-wifi
        if test -s original; then
          r=$(cat processor)
          if [[ $(cat "$r/state") == running ]]; then
            printf stop > "$r/state"
          fi
          cat original > "$r/firmware"
        fi
      '';
    };
  };
}
