{
  config,
  lib,
  pkgs,
  phonewave,
  ...
}:
let
  mount = "/run/cepheus/modem";
  # Both the kernel and tqftpserv follow this link at runtime.
  dmail = pkgs.callPackage ../../packages/dmail.nix { inherit phonewave; };
  firmware =
    pkgs.buildPackages.runCommand "cepheus-modem-link"
      {
        passthru.compressFirmware = false;
      }
      ''
        mkdir -p "$out/lib/firmware"
        ln -s ${mount}/image "$out/lib/firmware/mpss"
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
    networking.modemmanager.enable = lib.mkForce false;
    environment.systemPackages = [ dmail ];
    services.dbus.packages = [ dmail ];
    systemd.packages = [ dmail ];
    systemd.tmpfiles.rules = [
      "L+ /usr/lib/dmail/modem-setup - - - - ${dmail}/lib/dmail/modem-setup"
    ];
    systemd.services.dmail = {
      wantedBy = [ "multi-user.target" ];
      after = [ "cepheus-wifi.service" ];
      requires = [ "cepheus-wifi.service" ];
      serviceConfig = {
        ExecStartPre = "${dmail}/lib/dmail/modem-setup";
        Environment = "PATH=${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.systemd
            pkgs.qrtr
            dmail
          ]
        }";
      };
    };
    environment.etc."dmail/device.toml".text = ''
      [data]
      ipa_netdev = "rmnet_ipa0"
      dpm = { ep_type = "embedded", iface = 1, rx = 2, tx = 24 }
      qmap = "v4"
      dl_datagrams = 16
      dl_datagram_size = 8192
      mtu_max = 1492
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
