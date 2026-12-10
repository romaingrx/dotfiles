# An always-on `opencode serve` on 127.0.0.1, so the OpenCode desktop app on the laptop keeps
# this machine's projects and threads in one list. It is reached through `tailscale serve`
# (HTTPS on the tailnet), set once by hand because it needs root:
#   sudo tailscale serve --bg --https=4096 http://127.0.0.1:4096
# The password stays out of the store: the first start writes a random one to
# ~/.config/opencode/server.env. Log in as `opencode` with it.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.opencodeServer;
  envFile = "${config.xdg.configHome}/opencode/server.env";
  makePassword = pkgs.writeShellScript "opencode-server-password" ''
    set -eu
    [ -s ${envFile} ] && exit 0
    umask 077
    mkdir -p "$(dirname ${envFile})"
    printf 'OPENCODE_SERVER_PASSWORD=%s\n' "$(${lib.getExe pkgs.openssl} rand -hex 24)" > ${envFile}
  '';
in
{
  imports = [ ./opencode.nix ];

  options.dotfiles.opencodeServer = {
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.opencode;
      description = "OpenCode build the server runs.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 4096;
      description = "Local port the server listens on.";
    };
  };

  config = {
    home.packages = [ cfg.package ];

    systemd.user.services.opencode-server = {
      Unit = {
        Description = "OpenCode server for the desktop app";
        After = [ "middleman-proxy.service" ];
      };
      Service = {
        ExecStartPre = makePassword;
        EnvironmentFile = "-${envFile}";
        # Sessions start in the project the client picks; start in $HOME so it lists ~/dev.
        WorkingDirectory = config.home.homeDirectory;
        # Agents run git, nix, uv and the rest of the profile.
        Environment = [
          "PATH=${config.home.profileDirectory}/bin:/usr/local/bin:/usr/bin:/bin"
        ];
        ExecStart = lib.escapeShellArgs [
          (lib.getExe cfg.package)
          "serve"
          "--hostname"
          "127.0.0.1"
          "--port"
          (toString cfg.port)
        ];
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = [ "default.target" ];
    };
  };
}
