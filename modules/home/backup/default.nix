# Nightly encrypted restic backups to R2, one repository per host in a shared bucket.
# A host picks its folders; credentials come from secrets/backup.yaml. See docs/backup.md.
{
  config,
  lib,
  pkgs,
  osConfig ? null,
  ...
}:
let
  cfg = config.dotfiles.backup;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  inherit (config.home) homeDirectory profileDirectory;
  inherit (config.sops) placeholder secrets templates;

  # Only what a tool can rebuild: an ambiguous name such as "build" may hold real files.
  exclude = [
    "node_modules"
    ".venv"
    "venv"
    ".nix-venv"
    ".pixi"
    ".terraform"
    ".direnv"
    ".next"
    ".cache"
    ".mypy_cache"
    ".pytest_cache"
    ".ruff_cache"
    "__pycache__"
    ".DS_Store"
  ]
  ++ cfg.exclude;

  backupArgs = [ "--exclude-caches" ];
  retention = [
    "--keep-daily 30"
    "--keep-monthly 24"
  ];

  # The upstream wrapper: restic with this host's repository and credentials.
  restic = "${profileDirectory}/bin/restic-${cfg.name}";

  # home-manager schedules restic only on Linux (nix-community/home-manager#7924),
  # so this mirrors its systemd service for launchd.
  nightly = pkgs.writeShellApplication {
    name = "restic-nightly";
    text = ''
      notify_failure() {
        /usr/bin/osascript -e 'display notification "See ~/Library/Logs/restic-backup.log" with title "Backup failed"' || true
      }
      trap notify_failure ERR

      echo "=== $(date)"
      ${restic} backup ${lib.escapeShellArgs backupArgs} \
        --exclude-file=${pkgs.writeText "restic-exclude" (lib.concatLines exclude)} \
        ${lib.escapeShellArgs cfg.paths}
      ${restic} unlock
      ${restic} forget --prune ${lib.concatStringsSep " " retention}
      # A different slice each day, so a month of runs reads back the whole repository.
      ${restic} check --read-data-subset="$(date +%-d)/31"
    '';
  };

  backup = pkgs.writeShellApplication {
    name = "backup";
    text = ''
      usage() {
        cat <<'USAGE'
      backup now                       run the nightly job now
      backup list                      list snapshots
      backup restore <path> [snapshot] restore into ~/Restores (default: latest)
      backup <restic command>          anything else goes to restic, e.g. backup stats
      USAGE
      }

      case "''${1:-}" in
        "" | help | -h | --help) usage ;;
        now)
          ${
            if isDarwin then
              "exec ${lib.getExe nightly}"
            else
              "exec systemctl --user start --wait restic-backups-${cfg.name}.service"
          }
          ;;
        list) exec ${restic} snapshots ;;
        restore)
          [ $# -ge 2 ] || { usage >&2; exit 2; }
          # Resolve symlinked parents: restic stores real paths. The path itself may be gone.
          path="$(${pkgs.coreutils}/bin/realpath -m "$2")"
          target="$HOME/Restores/$(date +%Y-%m-%d_%H%M%S)"
          ${restic} restore "''${3:-latest}" --target "$target" --include "$path"
          echo "Restored into $target"
          ;;
        *) exec ${restic} "$@" ;;
      esac
    '';
  };
in
{
  options.dotfiles.backup = {
    enable = lib.mkEnableOption "nightly restic backups to R2";
    name = lib.mkOption {
      type = lib.types.str;
      default = osConfig.networking.hostName;
      defaultText = lib.literalExpression "osConfig.networking.hostName";
      description = "Folder of this host's repository in the bucket.";
    };
    paths = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      example = [ "/home/me/Documents" ];
      description = "Absolute folders to back up. Give real paths: restic does not follow symlinks.";
    };
    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Restic exclude patterns, on top of the shared rebuildable folders.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.dotfiles.secrets.enable;
        message = "dotfiles.backup needs dotfiles.secrets.enable for the R2 credentials.";
      }
    ];

    sops = {
      secrets =
        lib.genAttrs
          [
            "restic_bucket"
            "restic_password"
            "r2_access_key_id"
            "r2_secret_access_key"
          ]
          (_: {
            sopsFile = ../../../users/romaingrx/secrets/backup.yaml;
          });
      templates = {
        "restic-repository".content = "${placeholder.restic_bucket}/${cfg.name}";
        "restic-env".content = ''
          AWS_ACCESS_KEY_ID=${placeholder.r2_access_key_id}
          AWS_SECRET_ACCESS_KEY=${placeholder.r2_secret_access_key}
          AWS_DEFAULT_REGION=auto
        '';
      };
    };

    services.restic = {
      enable = true;
      backups.${cfg.name} = {
        repositoryFile = templates."restic-repository".path;
        passwordFile = secrets.restic_password.path;
        environmentFile = templates."restic-env".path;
      }
      // lib.optionalAttrs isLinux {
        inherit (cfg) paths;
        inherit exclude;
        extraBackupArgs = backupArgs;
        pruneOpts = retention;
        timerConfig = {
          OnCalendar = "02:30";
          Persistent = true;
        };
      };
    };

    home.packages = [ backup ];

    # Runs on wake when the Mac slept through 02:30.
    launchd.agents.restic-backup = lib.mkIf isDarwin {
      enable = true;
      config = {
        ProgramArguments = [
          "/usr/bin/caffeinate"
          "-i"
          (lib.getExe nightly)
        ];
        StartCalendarInterval = [
          {
            Hour = 2;
            Minute = 30;
          }
        ];
        StandardOutPath = "${homeDirectory}/Library/Logs/restic-backup.log";
        StandardErrorPath = "${homeDirectory}/Library/Logs/restic-backup.log";
      };
    };
  };
}
