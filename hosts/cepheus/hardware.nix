{ config, lib, ... }:
{
  cepheus.usbNetwork.enable = true;
  cepheus.wifi.enable = lib.mkDefault true;
  networking.networkmanager.wifi.powersave = false;

  # The test account has passwordless sudo. Limit SSH to the USB cable.
  services.openssh.openFirewall = false;
  networking.firewall.interfaces.usb0.allowedTCPPorts =
    lib.mkIf config.cepheus.usbNetwork.enable config.services.openssh.ports;
}
