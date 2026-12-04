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
      ];
      EnvironmentVariables.PATH = "${lib.makeBinPath [ pkgs.uv ]}:/usr/bin:/bin";
      RunAtLoad = true;
      KeepAlive = true;
      StandardErrorPath = "${home}/Library/Logs/middleman-proxy.log";
    };
  };
}
