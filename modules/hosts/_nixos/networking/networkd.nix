{
  pkgs,
  config,
  lib,
  ...
}:
let
  browserLimits = pkgs.callPackage ../../../../apps/browser/browser-limits { };
  dns = import ../../../packages/_dns.nix;
  identity = "${config.users.users.and-rs.home}/.ssh/agenix";
  dnsRules = "${browserLimits}/bin/browser-limits-rules --identity ${lib.escapeShellArg identity} --output /var/lib/browser-limits/dnsmasq.conf";
in
{
  environment.systemPackages = [ browserLimits ];
  systemd.services.dnsmasq.restartTriggers = [ browserLimits ];

  systemd.timers.browser-limits-refresh = {
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "15m";
      OnUnitActiveSec = "6h";
      Unit = "browser-limits-refresh.service";
    };
  };

  systemd.services.browser-limits-refresh = {
    description = "Refresh browser limits DNS rules";
    script = ''
      changed=$(${dnsRules} dns-refresh) || exit 1
      if [ "$changed" = changed ]; then
        ${pkgs.systemd}/bin/systemctl try-restart dnsmasq.service
      fi
    '';
    serviceConfig = {
      Type = "oneshot";
      StateDirectory = "browser-limits";
      StateDirectoryMode = "0700";
      UMask = "0077";
    };
  };

  systemd.services.browser-limits-rules = {
    description = "Decrypt and compile browser limits DNS rules";
    before = [ "dnsmasq.service" ];
    requiredBy = [ "dnsmasq.service" ];
    partOf = [ "dnsmasq.service" ];
    restartTriggers = [ ../../../../secrets/browser-limits.age ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "browser-limits";
      StateDirectoryMode = "0700";
      UMask = "0077";
      ExecStart = "${dnsRules} dns";
    };
  };

  services = {
    # tailscale.enable = true;
    resolved.enable = true;
    resolved.settings.Resolve = {
      DNSSEC = false;
    };

    dnsmasq = {
      enable = true;
      settings = {
        listen-address = dns.local;
        bind-interfaces = true;
        server = [ dns.upstream ];
        no-resolv = true;
        conf-file = "/var/lib/browser-limits/dnsmasq.conf";
        cache-size = 1000;
      };
    };
  };

  networking = {
    useDHCP = false;
    hostName = "M16";
    useNetworkd = true;
    wireless.iwd.enable = true;
    nameservers = [ dns.local ]; # dnsmasq setup
    networkmanager.enable = false; # disable in favor if networkd
    firewall = {
      enable = true;
      allowedTCPPorts = [
        27037
        47624
      ];
      allowedUDPPorts = [
        4380
        27000
        27015
      ];
      allowedUDPPortRanges = [
        {
          from = 60000;
          to = 61000;
        }
      ];
    };
  };

  systemd.network = {
    wait-online.timeout = 10;
    wait-online.anyInterface = true;
    networks = {
      "40-wired" = {
        matchConfig.Name = "eno2";
        networkConfig = {
          DHCP = "yes";
          DNS = dns.local;
        };
        dhcpV4Config.UseDNS = false;
        dhcpV6Config.UseDNS = false;
      };
      "40-wireless" = {
        matchConfig.Name = "wlan0";
        networkConfig = {
          DHCP = "yes";
          DNS = dns.local;
        };
        dhcpV4Config.UseDNS = false;
        dhcpV6Config.UseDNS = false;
      };
      # "50-tailscale" = {
      #   matchConfig.Name = "tailscale0";
      # };
    };
  };

  boot.kernel.sysctl."net.ipv4.ip_forward" = 1;
}
