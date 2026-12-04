# OpenCode's built-in Anthropic, OpenAI and Google providers, plus OpenRouter models, sent
# through the middleman proxy with a decoy key: the proxy swaps it for a fresh Hawk token.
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
      # OpenCode does not know the gateway's OpenRouter names, so they are listed here.
      middleman = throughProxy "/openai/v1" // {
        name = "Middleman";
        npm = "@ai-sdk/openai-compatible";
        models."openrouter/z-ai/glm-5.3".name = "GLM 5.3";
      };
    };
  };
}
