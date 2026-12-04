# A localhost proxy to Hawk's middleman gateway, always running, so clients that take only a
# fixed key (OpenCode, Zed, scripts) reach it with a decoy key: see middleman_proxy.py.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  home = config.home.homeDirectory;
  port = 8787;
  proxy = "http://127.0.0.1:${toString port}";
in
{
  launchd.agents.middleman-proxy = {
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
        (toString port)
      ];
      EnvironmentVariables.PATH = "${lib.makeBinPath [ pkgs.uv ]}:/usr/bin:/bin";
      RunAtLoad = true;
      KeepAlive = true;
      StandardErrorPath = "${home}/Library/Logs/middleman-proxy.log";
    };
  };

  # OpenCode's built-in Anthropic, OpenAI and Google providers, sent through the proxy with a
  # decoy key.
  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    provider = {
      anthropic.options = {
        baseURL = "${proxy}/anthropic/v1";
        apiKey = "decoy";
      };
      openai.options = {
        baseURL = "${proxy}/openai/v1";
        apiKey = "decoy";
      };
      google.options = {
        baseURL = "${proxy}/google-ai/v1beta";
        apiKey = "decoy";
      };
    };
  };
}
