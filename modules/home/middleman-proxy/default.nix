# A localhost proxy to Hawk's middleman gateway, always running, so clients that take only a
# fixed key (OpenCode, Zed, scripts) reach it with a decoy key: see middleman_proxy.py.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.dotfiles.middlemanProxy;
  home = config.home.homeDirectory;
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  args = [
    (lib.getExe pkgs.uv)
    "run"
    "--script"
    "${./middleman_proxy.py}"
    "--agent-c"
    "${home}/dev/agent-c"
    "--port"
    (toString cfg.port)
    "--upstream"
    cfg.upstream
    "--cluster"
    cfg.clusterUpstream
  ];
  # uv runs `hawk-token` through the agent-c project, which needs git and a shell.
  path = "${
    lib.makeBinPath [
      pkgs.uv
      pkgs.git
    ]
  }:/usr/bin:/bin";
in
{
  options.dotfiles.middlemanProxy = {
    port = lib.mkOption {
      type = lib.types.port;
      default = 8787;
      description = "Local port the proxy listens on.";
    };
    upstream = lib.mkOption {
      type = lib.types.str;
      default = "https://middleman.hawk.internal.trajectorylabs.com";
      description = "Middleman root the proxy forwards to: Claude, OpenAI and Gemini models.";
    };
    clusterUpstream = lib.mkOption {
      type = lib.types.str;
      # It answers on the tailnet only.
      default = "https://middleman-cluster.hawk.internal.trajectorylabs.com:8443";
      description = "Middleman root for requests under /cluster/: OpenRouter models.";
    };
    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "http://127.0.0.1:${toString cfg.port}";
      description = "Root URL clients send their requests to.";
    };
  };

  config.launchd.agents.middleman-proxy = lib.mkIf isDarwin {
    enable = true;
    config = {
      ProgramArguments = args;
      EnvironmentVariables.PATH = path;
      RunAtLoad = true;
      KeepAlive = true;
      StandardErrorPath = "${home}/Library/Logs/middleman-proxy.log";
    };
  };

  config.systemd.user.services.middleman-proxy = lib.mkIf isLinux {
    Unit.Description = "Localhost proxy to Hawk's middleman gateway";
    Service = {
      ExecStart = lib.escapeShellArgs args;
      Environment = [ "PATH=${path}" ];
      Restart = "always";
      RestartSec = 5;
    };
    Install.WantedBy = [ "default.target" ];
  };
}
