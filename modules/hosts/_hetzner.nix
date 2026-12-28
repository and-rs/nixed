{
  config,
  options,
  pkgs,
  lib,
  ...
}:
let
  isDarwin = options ? launchd;
  isLinux = options ? systemd;
  cfg = config.nixed.features.hetzner;

  homeDir = lib.removeSuffix "/" (toString config.users.users.and-rs.home);
  mountPoint = "${homeDir}/Mounts/Hetzner";
  identity = "${homeDir}/.ssh/${if isDarwin then "agenix-darwin" else "agenix"}";
  secretPath = config.age.secrets.hetzner.path;

  rcloneFlags = [
    "--vfs-cache-mode=writes"
    "--vfs-write-back=1s"
    "--dir-cache-time=10s"
    "--attr-timeout=1s"
    "--vfs-read-chunk-size=16M"
    "--vfs-read-chunk-size-limit=2G"
    "--timeout=5s"
    "--contimeout=10s"
    "--low-level-retries=1"
    "--retries=1"
  ];

  rcloneArgs = builtins.concatStringsSep " " rcloneFlags;

  rcloneStartScript = pkgs.writeShellScript "rclone-hetzner-start" ''
    set -euo pipefail

    if [ ! -f "${secretPath}" ]; then
      exit 1
    fi

    RAW_PASS=$(${pkgs.coreutils}/bin/cat "${secretPath}" | ${pkgs.coreutils}/bin/tr -d '\r\n')

    export RCLONE_CONFIG_HETZNER_TYPE="webdav"
    export RCLONE_CONFIG_HETZNER_URL="https://u555854.your-storagebox.de"
    export RCLONE_CONFIG_HETZNER_VENDOR="other"
    export RCLONE_CONFIG_HETZNER_USER="u555854"
    export RCLONE_CONFIG_HETZNER_PASS=$(${pkgs.rclone}/bin/rclone obscure "$RAW_PASS")

    ${pkgs.coreutils}/bin/mkdir -p "${mountPoint}"

    exec ${pkgs.rclone}/bin/rclone mount hetzner: "${mountPoint}" ${rcloneArgs}
  '';
in
{
  options.nixed.features.hetzner.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Decrypt Hetzner credentials and mount the storage box.";
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        environment.systemPackages = [ pkgs.rclone ];

        age.identityPaths = [ identity ];

        age.secrets.hetzner = {
          file = ../../secrets/hetzner.age;
          owner = "and-rs";
          group = if isDarwin then "staff" else "users";
          mode = "0400";
        };
      }
      (lib.optionalAttrs isLinux {
        systemd.user.services.rclone-hetzner = {
          description = "Mount Hetzner with rclone";
          after = [ "network-online.target" ];
          wantedBy = [ "default.target" ];
          serviceConfig = {
            Type = "notify";
            Environment = [ "PATH=/run/wrappers/bin:/run/current-system/sw/bin" ];
            ExecStart = "${rcloneStartScript}";
            ExecStop = "/run/wrappers/bin/fusermount3 -u ${mountPoint}";
            Restart = "on-failure";
            RestartSec = "10s";
          };
        };
      })
      (lib.optionalAttrs isDarwin {
        launchd.user.agents.rclone-hetzner = {
          serviceConfig = {
            Label = "com.and-rs.rclone-hetzner";
            ProgramArguments = [ "${rcloneStartScript}" ];
            RunAtLoad = true;
            KeepAlive = {
              SuccessfulExit = false;
            };
            StandardOutPath = "${homeDir}/Library/Logs/rclone-hetzner.log";
            StandardErrorPath = "${homeDir}/Library/Logs/rclone-hetzner.error.log";
          };
        };
      })
    ]
  );
}
