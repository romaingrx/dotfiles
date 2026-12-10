# SSH tunnels from this Mac to the OpenCode servers on remote machines
# (modules/home/opencode-server.nix). Add each one to the OpenCode desktop app as a server at
# http://127.0.0.1:<localPort>, paired with `ssh <host> opencode pair --url http://127.0.0.1:<localPort>`.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.opencodeTunnels;
  home = config.home.homeDirectory;
  tunnel = name: t: {
    name = "opencode-tunnel-${name}";
    value = {
      enable = true;
      config = {
        ProgramArguments = [
          "/usr/bin/ssh"
          "-N"
          "-o"
          "ExitOnForwardFailure=yes"
          "-o"
          "ServerAliveInterval=30"
          "-o"
          "BatchMode=yes"
          "-L"
          "127.0.0.1:${toString t.localPort}:127.0.0.1:${toString t.remotePort}"
          t.host
        ];
        RunAtLoad = true;
        KeepAlive = true;
        # Wait between retries while the machine is off or the tailnet is down.
        ThrottleInterval = 30;
        StandardErrorPath = "${home}/Library/Logs/opencode-tunnel-${name}.log";
      };
    };
  };
in
{
  options.dotfiles.opencodeTunnels = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          host = lib.mkOption {
            type = lib.types.str;
            description = "SSH host, as ~/.ssh/config names it.";
          };
          localPort = lib.mkOption {
            type = lib.types.port;
            description = "Port on this Mac the desktop app connects to.";
          };
          remotePort = lib.mkOption {
            type = lib.types.port;
            default = 4096;
            description = "Port the remote OpenCode server listens on.";
          };
        };
      }
    );
    default = { };
    description = "OpenCode servers to reach through SSH, by name.";
  };

  config.launchd.agents = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (lib.mapAttrs' tunnel cfg);
}
