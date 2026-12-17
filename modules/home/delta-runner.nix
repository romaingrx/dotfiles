# Serve Delta turns from this machine (`delta runner serve`), always running.
# The runner can lose Delta Cloud and stay offline without exiting, so a timer restarts it
# once its journal says it has been offline for 5 minutes.
# Delta installs and updates itself in ~/.local/bin, outside Nix: install it once by hand.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.deltaRunner;
  home = config.home.homeDirectory;
  delta = "${home}/.local/bin/delta";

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
  options.dotfiles.deltaRunner.name = lib.mkOption {
    type = lib.types.str;
    description = "Name the runner shows in Delta's runner pickers.";
  };

  config.systemd.user = {
    services.delta-runner = {
      Unit = {
        Description = "Delta runner ${cfg.name}";
        ConditionPathExists = delta;
      };
      Service = {
        ExecStart = lib.escapeShellArgs [
          delta
          "runner"
          "serve"
          "--name"
          cfg.name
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
}
