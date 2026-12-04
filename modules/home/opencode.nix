# OpenCode's built-in Anthropic, OpenAI and Google providers, sent through the middleman proxy
# with a decoy key: the proxy swaps it for a fresh Hawk token.
{ config, ... }:
let
  inherit (config.dotfiles.middlemanProxy) url;
  throughProxy = path: {
    options = {
      baseURL = "${url}${path}";
      apiKey = "decoy";
    };
  };
in
{
  imports = [ ./middleman-proxy ];

  xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    provider = {
      anthropic = throughProxy "/anthropic/v1";
      openai = throughProxy "/openai/v1";
      google = throughProxy "/google-ai/v1beta";
    };
  };
}
