# Power profile switching via TuneD's power-profiles-daemon compatibility layer.
#
# Upstream power-profiles-daemon only probes platform_profile, intel_pstate, and
# amd_pstate, so on SM8150 (qcom-cpufreq-hw) it falls back to a no-op
# placeholder driver. TuneD exposes the same org.freedesktop.UPower.PowerProfiles
# and net.hadess.PowerProfiles D-Bus interfaces that Denial uses, while actually
# tuning the three CPU clusters and the Adreno 640 GPU devfreq node.
{ lib, ... }:
{
  services.upower.enable = lib.mkDefault true;

  services.tuned = {
    enable = lib.mkDefault true;
    ppdSupport = lib.mkDefault true;

    ppdSettings = {
      main = {
        default = lib.mkDefault "balanced";
        battery_detection = lib.mkDefault true;
      };
      profiles = {
        power-saver = "cepheus-powersave";
        balanced = "cepheus-balanced";
        performance = "cepheus-performance";
      };
      battery = {
        balanced = "cepheus-balanced";
      };
    };

    profiles = {
      cepheus-powersave = {
        main.summary = "Keep schedutil responsive with capped SM8150 clocks for battery life";
        cpu.governor = "schedutil";
        sysfs = {
          "/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq" = "1209600";
          "/sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq" = "1497600";
          "/sys/devices/system/cpu/cpufreq/policy7/scaling_max_freq" = "1401600";
          "/sys/class/devfreq/2c00000.gpu/max_freq" = "427000000";
        };
      };

      cepheus-balanced = {
        main.summary = "Default schedutil governor with full SM8150 clock range";
        cpu.governor = "schedutil";
        sysfs = {
          "/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq" = "1785600";
          "/sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq" = "2419200";
          "/sys/devices/system/cpu/cpufreq/policy7/scaling_max_freq" = "2841600";
          "/sys/class/devfreq/2c00000.gpu/max_freq" = "585000000";
        };
      };

      cepheus-performance = {
        main.summary = "Performance governor with full SM8150 CPU and GPU clocks";
        cpu.governor = "performance";
        sysfs = {
          "/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq" = "1785600";
          "/sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq" = "2419200";
          "/sys/devices/system/cpu/cpufreq/policy7/scaling_max_freq" = "2841600";
          "/sys/class/devfreq/2c00000.gpu/max_freq" = "585000000";
        };
      };
    };
  };
}
