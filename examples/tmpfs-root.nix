# Import into a cepheus-base configuration. Keep the ext4 generation for recovery.
{
  cepheus.rootfs.tmpfsRoot = {
    enable = true;
    size = "25%";
    # Set persistSystem = false when managing /etc and /var/lib separately.
    # Set persistHome = false when managing the user home separately.
    persistSystem = true;
    persistHome = true;
  };
}
