# Import alongside the cepheus module on an existing ext4 installation.
{
  cepheus.rootfs.tmpfsRoot = {
    enable = true;
    size = "25%";
    persistHome = true;
  };
}
