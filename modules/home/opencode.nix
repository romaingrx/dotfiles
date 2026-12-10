# OpenCode's built-in Anthropic, OpenAI and Google providers, plus OpenRouter models, sent
# through the middleman proxy with a decoy key: the proxy swaps it for a fresh Hawk token.
{ config, lib, ... }:
let
  cfg = config.dotfiles.opencode;
  inherit (config.dotfiles.middlemanProxy) url;
  throughProxy = path: {
    options = {
      baseURL = "${url}${path}";
      apiKey = "decoy";
    };
  };
  # The gateway names an OpenRouter model `openrouter/<OpenRouter's name>`.
  openrouterModel = name: lib.nameValuePair "openrouter/${name}" { inherit name; };
in
{
  imports = [ ./middleman-proxy ];

  options.dotfiles.opencode.openrouterModels = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ "z-ai/glm-5.3" ];
    description = ''
      OpenRouter models OpenCode offers under the `middleman` provider, by OpenRouter's own
      name. OpenCode refuses a model its custom provider does not list.
    '';
  };

  config.xdg.configFile."opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    # Compact at about 440k tokens: the buffer is what stays free below a model's window
    # (1M Claude, 922k GPT, 1.05M Gemini). A window of 560k or less ignores it.
    compaction.buffer = 560000;
    provider = {
      anthropic = throughProxy "/anthropic/v1";
      openai = throughProxy "/openai/v1";
      google = throughProxy "/google-ai/v1beta" // {
        npm = "@opencode/ai/providers/google";
      };
      middleman = throughProxy "/cluster/openai/v1" // {
        name = "Middleman";
        npm = "@ai-sdk/openai-compatible";
        models = lib.listToAttrs (map openrouterModel cfg.openrouterModels);
      };
    };
  };
}
