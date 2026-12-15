# Zen Browser, the default browser (lib/apps), through the zen-browser flake's
# Home Manager module. This is the base every GUI host gets. A host changes
# containers and spaces in its home.nix:
#
#   dotfiles.zen = {
#     containers.Client = { id = 3; color = "orange"; icon = "briefcase"; };  # add
#     spaces.Client = { position = 3000; icon = "🤝"; container = "Client"; };
#     spaces.Work.enable = false;                                             # remove
#     spaces.Personal.icon = "🏡";                                            # tweak
#   };
#
# and anything else directly under `programs.zen-browser`, where the values
# below are defaults.
#
# Close Zen before switching: activation rewrites its session file to apply
# spaces, and skips that step while Zen runs.
{
  config,
  lib,
  inputs,
  ...
}:
let
  inherit (lib) mkDefault mkOption types;
  cfg = config.dotfiles.zen;
  theme = import ../../../lib/theme;
  defaults = lib.mapAttrs (_: mkDefault);

  containers = lib.filterAttrs (_: c: c.enable) cfg.containers;
  spaces = lib.filterAttrs (_: s: s.enable) cfg.spaces;
  danglingSpaces = lib.filterAttrs (
    _: s: s.container != null && !(containers ? ${s.container})
  ) spaces;

  # Extensions to force-install, by extension ID, as their AMO slug.
  extensions = {
    "uBlock0@raymondhill.net" = "ublock-origin";
    "{d634138d-c276-4fc8-924b-40a0ea21d284}" = "1password-x-password-manager";
    "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
  };

  enableOption = lib.mkEnableOption "this entry" // {
    default = true;
  };
in
{
  imports = [ inputs.zen-browser.homeModules.beta ];

  options.dotfiles.zen = {
    # Only GUI hosts import this file; the headless profiles (devbox*,
    # devcontainer) do not.
    enable = lib.mkEnableOption "Zen Browser" // {
      default = true;
    };
    containers = mkOption {
      description = "Containers, by name. Home Manager validates color and icon.";
      default = { };
      type = types.attrsOf (
        types.submodule {
          options = {
            enable = enableOption;
            # Cookies are stored under the id: never change an existing one.
            id = mkOption { type = types.ints.positive; };
            color = mkOption { type = types.str; };
            icon = mkOption { type = types.str; };
          };
        }
      );
    };
    spaces = mkOption {
      description = "Spaces, by name. Pins and themes go under programs.zen-browser.";
      default = { };
      type = types.attrsOf (
        types.submodule {
          options = {
            enable = enableOption;
            position = mkOption { type = types.ints.unsigned; };
            icon = mkOption {
              type = types.nullOr types.str;
              default = null;
            };
            container = mkOption {
              type = types.nullOr types.str;
              default = null;
              description = "Name of the container new tabs open in.";
            };
          };
        }
      );
    };
  };

  config = lib.mkMerge [
    {
      # Defaults, field by field, so a host tweaks one field without mkForce.
      dotfiles.zen = {
        containers = {
          Personal = defaults {
            id = 1;
            color = "purple";
            icon = "fingerprint";
          };
          Work = defaults {
            id = 2;
            color = "blue";
            icon = "briefcase";
          };
        };
        spaces = {
          Personal = defaults {
            position = 1000;
            icon = "🏠";
            container = "Personal";
          };
          Work = defaults {
            position = 2000;
            icon = "💼";
            container = "Work";
          };
        };
      };
    }

    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = danglingSpaces == { };
          message = "dotfiles.zen.spaces: ${lib.concatStringsSep ", " (lib.attrNames danglingSpaces)} name a container that is missing or disabled.";
        }
      ];

      programs.zen-browser = {
        enable = true;

        # Keep the upstream code signature: "wrapped" edits the .app, which
        # breaks the 1Password integration, Touch ID and Gatekeeper. Policies
        # then go to the app.zen-browser.zen defaults domain.
        darwin.packageMode = "signed";

        policies =
          defaults {
            DisableTelemetry = true;
            DisableFirefoxStudies = true;
            DisablePocket = true;
            DisableAppUpdate = true; # Nix updates it.
            # 1Password fills passwords; Zen's own manager stays off.
            PasswordManagerEnabled = false;
            OfferToSaveLogins = false;
          }
          # Merged per key, so a host adds an extension or filter list beside these.
          // {
            ExtensionSettings = lib.mapAttrs (_: slug: {
              installation_mode = "force_installed";
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
            }) extensions;
            "3rdparty".Extensions."uBlock0@raymondhill.net".toOverwrite.filterLists = [
              "user-filters"
              "ublock-filters"
              "ublock-badware"
              "ublock-privacy"
              "ublock-quick-fixes"
              "ublock-unbreak"
              "easylist"
              "easyprivacy"
              "urlhaus-1"
              "plowe-0"
              "fanboy-cookiemonster"
              "ublock-cookies-easylist"
            ];
          };

        profiles.default = {
          id = 0;
          isDefault = true;

          presets.betterfox.enable = mkDefault true;
          presets.catppuccin = defaults {
            enable = true;
            # lib/theme says "mocha"; the preset wants "Mocha".
            flavor = lib.toUpper (lib.substring 0 1 theme.flavor) + lib.substring 1 (-1) theme.flavor;
          };

          # Zen rewrites search.json.mozlz4, so it is always replaced.
          search = {
            force = mkDefault true;
            default = mkDefault "ddg";
            privateDefault = mkDefault "ddg";
          };

          settings = defaults {
            "browser.contentblocking.category" = "strict";
            # DNS over HTTPS only (mode 3: no plain DNS fallback), via Quad9.
            "network.trr.mode" = 3;
            "network.trr.uri" = "https://dns.quad9.net/dns-query";
            "network.trr.custom_uri" = "https://dns.quad9.net/dns-query";
            "signon.rememberSignons" = false;
          };

          # Zen replaces the containers.json symlink on every launch; without
          # force the next switch refuses to overwrite it.
          containersForce = mkDefault true;
          containers = lib.mapAttrs (_: c: { inherit (c) id color icon; }) containers;
          spaces = lib.mapAttrs (_: s: {
            inherit (s) position icon;
            container = if s.container == null then null else containers.${s.container}.id or null;
          }) spaces;
        };
      };
    })
  ];
}
