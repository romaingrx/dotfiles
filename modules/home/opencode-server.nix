# An always-on `opencode serve` on 127.0.0.1, so the OpenCode desktop app on the laptop keeps
# this machine's projects and threads in one list. It listens on loopback only, and the laptop
# reaches it through an SSH tunnel (modules/home/opencode-tunnel.nix), so it stays off the
# tailnet. Pair a client with `opencode pair --url http://127.0.0.1:<tunnel port>` (one-time
# link); never `--remote`, which exposes the server to the internet.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.opencodeServer;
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
      description = "Loopback port the server listens on.";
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
        WorkingDirectory = config.home.homeDirectory;
        # Agents run git, nix, uv and the rest of the profile.
        Environment = [
          "PATH=${config.home.profileDirectory}/bin:/nix/var/nix/profiles/default/bin:/usr/local/bin:/usr/bin:/bin"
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
