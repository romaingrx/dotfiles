# Delta (delta.dev) from Zed's official flake, which builds for Linux only: macOS keeps
# Delta.app, which updates itself. Renovate's flake.lock refresh brings new releases.
#
# With `dotfiles.delta.runner` set, the machine also serves Delta turns under that name
# (`delta runner serve`). The runner can lose Delta Cloud and stay offline without exiting,
# so a timer restarts it once its journal says it has been offline for 5 minutes.
# Sign in once with `delta auth login`.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (config.dotfiles.delta) runner;
  home = config.home.homeDirectory;
  delta = inputs.delta.packages.${pkgs.stdenv.hostPlatform.system}.default;

  watchdog = pkgs.writeShellApplication {
    name = "delta-runner-watchdog";
    text = ''
      last=$(journalctl --user --unit=delta-runner --grep='Runner is (on|off)line' --lines=1 --output=short-unix --quiet --no-pager)
      if [[ $last == *"Runner is offline"* ]] && (($(date +%s) - ''${last%%.*} >= 300)); then
        echo "delta runner offline for 5 minutes, restarting it"
        systemctl --user restart delta-runner
      fi
    '';
  };
in
{
  options.dotfiles.delta.runner = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Serve Delta turns from this machine under this runner name.";
  };

  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    lib.mkMerge [
      { home.packages = [ delta ]; }

      (lib.mkIf (runner != null) {
        systemd.user = {
          services.delta-runner = {
            Unit.Description = "Delta runner ${runner}";
            Service = {
              ExecStart = lib.escapeShellArgs [
                (lib.getExe delta)
                "runner"
                "serve"
                "--name"
                runner
              ];
              # Turns run tools from the Nix profile and ~/.local/bin, as in a login shell.
              Environment = [ "PATH=${home}/.local/bin:${home}/.nix-profile/bin:/usr/local/bin:/usr/bin:/bin" ];
              Restart = "always";
              RestartSec = 5;
            };
            Install.WantedBy = [ "default.target" ];
          };

          services.delta-runner-watchdog = {
            Unit.Description = "Restart the Delta runner when it stays offline";
            Service = {
              Type = "oneshot";
              ExecStart = lib.getExe watchdog;
            };
          };

          timers.delta-runner-watchdog = {
            Unit.Description = "Check the Delta runner every minute";
            Timer.OnCalendar = "minutely";
            Install.WantedBy = [ "timers.target" ];
          };
        };
      })
    ]
  );
}
