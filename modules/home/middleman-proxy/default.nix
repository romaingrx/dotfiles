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
      description = "Middleman root the proxy forwards to.";
    };
    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "http://127.0.0.1:${toString cfg.port}";
      description = "Root URL clients send their requests to.";
    };
  };

  config.launchd.agents.middleman-proxy = {
    enable = true;
    config = {
      ProgramArguments = [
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
      ];
      EnvironmentVariables.PATH = "${lib.makeBinPath [ pkgs.uv ]}:/usr/bin:/bin";
      RunAtLoad = true;
      KeepAlive = true;
      StandardErrorPath = "${home}/Library/Logs/middleman-proxy.log";
    };
  };
}
