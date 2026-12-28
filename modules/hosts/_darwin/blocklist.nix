{
  pkgs,
  config,
  lib,
  ...
}:
let
  browserLimits = pkgs.callPackage ../../../apps/browser/browser-limits { };
  dns = import ../../packages/_dns.nix;
  identity = "${config.users.users.and-rs.home}/.ssh/agenix-darwin";
  dnsmasqConf = pkgs.writeText "dnsmasq.conf" ''
    listen-address=${dns.local}
    port=53
    server=${dns.upstream}
    no-resolv
    conf-file=/var/lib/browser-limits/dnsmasq.conf
  '';

  dnsRules = pkgs.writeShellScript "browser-limits-dns-rules" ''
    exec ${browserLimits}/bin/browser-limits-rules "$@" \
      --identity ${lib.escapeShellArg identity} \
      --output /var/lib/browser-limits/dnsmasq.conf
  '';

  dnsmasqWrapper = pkgs.writeShellScript "dnsmasq-wrapper" ''
    ${dnsRules} dns || exit 1
    exec ${pkgs.dnsmasq}/bin/dnsmasq -k -C ${dnsmasqConf}
  '';
in
{
  environment.systemPackages = [
    pkgs.dnsmasq
    browserLimits
  ];

  networking.dns = [
    dns.local
  ];

  networking.knownNetworkServices = [
    "Wi-Fi"
    "Thunderbolt Ethernet"
    "USB 10/100/1000 LAN"
  ];

  launchd.daemons.dnsmasq = {
    script = "${dnsmasqWrapper}";
    serviceConfig = {
      KeepAlive = true;
      RunAtLoad = true;
      StandardErrorPath = "/var/log/dnsmasq.log";
    };
  };

  launchd.daemons.browser-limits-refresh = {
    script = ''
      changed=$(${dnsRules} dns-refresh) || exit 1
      if [ "$changed" = changed ]; then
        /bin/launchctl kickstart -k system/org.nixos.dnsmasq
      fi
    '';
    serviceConfig = {
      RunAtLoad = true;
      StartInterval = 21600;
      StandardErrorPath = "/var/log/browser-limits-refresh.log";
    };
  };

  system.activationScripts.postActivation.text = ''
    mkdir -p /var/lib/browser-limits
    chmod 0700 /var/lib/browser-limits

    echo "Reloading dnsmasq..."
    /bin/launchctl kickstart -k system/org.nixos.dnsmasq
  '';
}
