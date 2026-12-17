{ config, lib, ... }:
{
  cepheus.usbNetwork.enable = true;
  cepheus.wifi.enable = lib.mkDefault true;
  networking.networkmanager.wifi.powersave = false;

  # When SSH is enabled, open its ports only on the USB interface.
  services.openssh.openFirewall = lib.mkDefault false;
  networking.firewall.interfaces.usb0.allowedTCPPorts = lib.mkIf (
    config.cepheus.usbNetwork.enable && config.services.openssh.enable
  ) config.services.openssh.ports;
}
