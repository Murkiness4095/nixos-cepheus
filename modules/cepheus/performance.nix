# Memory and responsiveness tuning for Xiaomi 9 (SM8150, 7.2 GiB RAM).
#
# The cepheus kernel ships with CONFIG_ZRAM (zstd default), CONFIG_LRU_GEN
# (MGLRU enabled by default), and CONFIG_PSI. Enabling zramSwap with zstd
# and tuning the VM parameters for RAM-backed swap keeps both Denial and the
# Droidloom Android cell responsive under heavy multitasking without wearing
# the UFS flash.
{ lib, ... }:
{
  zramSwap = {
    enable = lib.mkDefault true;
    algorithm = lib.mkDefault "zstd";
    memoryPercent = lib.mkDefault 100;
    priority = lib.mkDefault 100;
  };

  boot.kernel.sysctl = {
    # Prefer compressing anonymous pages into zram over evicting hot page cache
    # (shared libraries, dex/oat, and Wayland assets).
    "vm.swappiness" = lib.mkDefault 180;
    # zram has zero seek latency; read a single page per fault.
    "vm.page-cluster" = lib.mkDefault 0;
    # Disable watermark boosting spikes that stall interactive frames.
    "vm.watermark_boost_factor" = lib.mkDefault 0;
    # Reclaim proactively in kswapd to avoid synchronous direct-reclaim jank.
    "vm.watermark_scale_factor" = lib.mkDefault 125;
    # Retain dentry/inode caches longer for faster app cold/warm launches.
    "vm.vfs_cache_pressure" = lib.mkDefault 50;
  };
}
