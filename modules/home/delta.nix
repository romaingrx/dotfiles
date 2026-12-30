# Delta (delta.dev) from Zed's official flake, which builds for Linux only: macOS keeps
# Delta.app, which updates itself. Renovate's flake.lock refresh brings new releases.
#
# With `dotfiles.delta.runner` set, the machine also serves Delta turns under that name
# (`delta runner serve`). The runner can lose Delta Cloud and stay offline without exiting,
# so a timer restarts it once its journal says it has been offline for 2 minutes.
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
  upstream = inputs.delta.packages.${pkgs.stdenv.hostPlatform.system}.default;
  # Upstream's wrapper puts Nix's libraries on LD_LIBRARY_PATH for GPU and window
  # libraries, and every tool a turn runs inherits it. On a non-NixOS host that breaks
  # the host's own binaries (ssh and curl fail on glibc), so call the bundle directly:
  # its RPATH already resolves the libraries a headless Delta loads.
  delta =
    if config.targets.genericLinux.enable then
      pkgs.runCommand "delta-${upstream.version}"
        {
          nativeBuildInputs = [ pkgs.makeWrapper ];
          meta.mainProgram = "delta";
        }
        ''
          makeWrapper ${upstream}/opt/delta/bin/delta $out/bin/delta \
            --set DELTA_UPDATE_EXPLANATION "Delta is managed by Nix; update the delta flake input."
        ''
    else
      upstream;

  watchdog = pkgs.writeShellApplication {
    name = "delta-runner-watchdog";
    text = ''
      last=$(journalctl --user --unit=delta-runner --grep='Runner is (on|off)line' --lines=1 --output=short-unix --quiet --no-pager)
      if [[ $last == *"Runner is offline"* ]] && (($(date +%s) - ''${last%%.*} >= 120)); then
        echo "delta runner offline for 2 minutes, restarting it"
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
            Timer = {
              OnCalendar = "minutely";
              # systemd may otherwise fire up to a minute late, which leaves a stuck runner offline longer.
              AccuracySec = "1s";
            };
            Install.WantedBy = [ "timers.target" ];
          };
        };
      })
    ]
  );
}
