{ ... }:
{
  services.tlp = {
    enable = true;
    settings = {
      # AC Settings (Must be explicit)
      CPU_SCALING_GOVERNOR_ON_AC = "performance";
      CPU_ENERGY_PERF_POLICY_ON_AC = "performance";
      PLATFORM_PROFILE_ON_AC = "performance";
      CPU_MAX_PERF_ON_AC = 70;
      CPU_MIN_PERF_ON_AC = 0;
      CPU_BOOST_ON_AC = 1;

      # Battery Settings
      CPU_SCALING_GOVERNOR_ON_BAT = "powersave";
      CPU_ENERGY_PERF_POLICY_ON_BAT = "power";
      PLATFORM_PROFILE_ON_BAT = "low-power";
      CPU_MAX_PERF_ON_BAT = 30;
      CPU_MIN_PERF_ON_BAT = 0;
      CPU_BOOST_ON_BAT = 0;

      # Charging thresholds
      START_CHARGE_THRESH_BAT0 = 40;
      STOP_CHARGE_THRESH_BAT0 = 80;
    };
  };
}
