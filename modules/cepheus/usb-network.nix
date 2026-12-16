{
  config,
  lib,
  pkgs,
  ...
}:
let
  gadget = "/sys/kernel/config/usb_gadget/cepheus";
in
{
  options.cepheus.usbNetwork.enable = lib.mkEnableOption "USB NCM debugging at 172.16.42.1";

  config = lib.mkIf config.cepheus.usbNetwork.enable {
    # Let the controller's appearance trigger setup, including late probes.
    services.udev.extraRules = ''
      ACTION=="add", SUBSYSTEM=="udc", TAG+="systemd", ENV{SYSTEMD_WANTS}+="cepheus-ncm@%k.service"
    '';
    systemd.services."cepheus-ncm@" = {
      description = "Cepheus USB NCM on %I";
      requires = [ "sys-kernel-config.mount" ];
      after = [ "sys-kernel-config.mount" ];
      path = [ pkgs.iproute2 ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        Environment = "CONTROLLER=%i";
      };
      script = ''
        mkdir -p ${gadget}
        cd ${gadget}
        echo 0x1d6b > idVendor
        echo 0x0104 > idProduct
        mkdir -p strings/0x409 configs/c.1/strings/0x409 functions/ncm.usb0
        echo Xiaomi > strings/0x409/manufacturer
        echo 'Mi 9 NCM' > strings/0x409/product
        echo NCM > configs/c.1/strings/0x409/configuration
        ln -sfn "$PWD/functions/ncm.usb0" configs/c.1/ncm.usb0
        echo "$CONTROLLER" > UDC
        iface=$(cat functions/ncm.usb0/ifname)
        ip address replace 172.16.42.1/24 dev "$iface"
        ip link set "$iface" up
      '';
      preStop = ''
        cd ${gadget}
        echo "" > UDC
        rm configs/c.1/ncm.usb0
        rmdir functions/ncm.usb0 configs/c.1/strings/0x409 configs/c.1 strings/0x409
        rmdir ${gadget}
      '';
    };
    networking.networkmanager.unmanaged = [ "interface-name:usb0" ];
    networking.firewall.interfaces.usb0.allowedUDPPorts = [ 67 ];
    services.dnsmasq = {
      enable = true;
      resolveLocalQueries = false;
      settings = {
        interface = "usb0";
        bind-dynamic = true;
        port = 0;
        dhcp-range = "172.16.42.2,172.16.42.254,255.255.255.0,1h";
        # Debug link only. Preserve the laptop's default route and DNS.
        dhcp-option = [
          "3"
          "6"
        ];
      };
    };
  };
}
