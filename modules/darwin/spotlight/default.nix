# Keep node_modules, build output, package stores and app caches out of
# Spotlight, and so out of Raycast and Finder search, which both read its
# index. Spotlight stays on: Raycast finds apps and files through it.
#
# The scan runs at every switch and once a day, so new projects are picked up
# without a rebuild. See exclude-junk.sh for which folders count as junk.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.spotlightJunk;
  home = config.users.users.${config.system.primaryUser}.home;
  exclude = pkgs.writeShellApplication {
    name = "spotlight-exclude-junk";
    text = builtins.readFile ./exclude-junk.sh;
  };
  env = lib.optionalString (cfg.extraPaths != [ ]) ''
    SPOTLIGHT_JUNK_EXTRA=${lib.escapeShellArg (lib.concatStringsSep "\n" cfg.extraPaths)} \
  '';
in
{
  options.spotlightJunk.extraPaths = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Extra folders to keep out of Spotlight and Time Machine on this host.";
  };

  config = {
    environment.systemPackages = [ exclude ];

    system.activationScripts.postActivation.text = lib.mkAfter ''
      echo "keeping junk folders out of Spotlight..." >&2
      ${env}${lib.getExe exclude} ${lib.escapeShellArg home} || true
    '';

    launchd.daemons.spotlight-exclude-junk.serviceConfig = {
      ProgramArguments = [
        "/bin/sh"
        "-c"
        "${env}exec ${lib.getExe exclude} ${lib.escapeShellArg home}"
      ];
      StartCalendarInterval = [
        {
          Hour = 13;
          Minute = 0;
        }
      ];
      ProcessType = "Background";
      LowPriorityIO = true;
      Nice = 10;
      StandardErrorPath = "/var/log/spotlight-exclude-junk.log";
    };
  };
}
