# Zen Browser, through the zen-browser flake's Home Manager module (built on
# Home Manager's Firefox module). This file is the base every GUI host gets;
# hosts change it in their own home.nix through `dotfiles.zen`:
#
#   dotfiles.zen = {
#     containers.Client = { id = 3; color = "orange"; icon = "briefcase"; };  # add
#     spaces.Client = { position = 3000; icon = "🤝"; container = "Client"; };
#     spaces.Work.enable = false;                                             # remove
#     spaces.Personal.icon = "🏡";                                            # tweak, no mkForce
#     extraExtensions."addon@darkreader.org" = "darkreader";                  # AMO slug
#   };
#
# Anything else is still set directly under `programs.zen-browser.*`: the base
# defines its values with mkDefault, so a plain host definition wins.
#
# Close Zen before switching: activation rewrites zen-sessions.jsonlz4 to apply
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

  # lib/theme names flavors in lower case ("mocha"); the preset wants "Mocha".
  capitalize = s: lib.toUpper (lib.substring 0 1 s) + lib.substring 1 (-1) s;

  containers = lib.filterAttrs (_: c: c.enable) cfg.containers;
  spaces = lib.filterAttrs (_: s: s.enable) cfg.spaces;

  # Spaces that name a container which is missing or disabled.
  danglingSpaces = lib.filterAttrs (
    _: s: s.container != null && !(containers ? ${s.container})
  ) spaces;

  amo = slug: "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
  extensions = {
    "uBlock0@raymondhill.net" = "ublock-origin";
    "{d634138d-c276-4fc8-924b-40a0ea21d284}" = "1password-x-password-manager";
  }
  // cfg.extraExtensions;

  containerModule = {
    options = {
      enable = lib.mkEnableOption "this container" // {
        default = true;
      };
      id = mkOption {
        type = types.ints.positive;
        # Home Manager asserts that ids are unique.
        description = ''
          Firefox's userContextId. Cookies and site data are stored under it,
          so changing it orphans them: never renumber an existing container.
        '';
      };
      color = mkOption {
        type = types.str;
        default = "toolbar";
        description = "One of Home Manager's container colors.";
      };
      icon = mkOption {
        type = types.str;
        default = "circle";
        description = "One of Home Manager's container icons.";
      };
    };
  };

  spaceModule = {
    options = {
      enable = lib.mkEnableOption "this space" // {
        default = true;
      };
      position = mkOption {
        type = types.ints.unsigned;
        default = 1000;
        description = "Position in the sidebar; lower comes first.";
      };
      icon = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Emoji or icon URI.";
      };
      container = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Name of the `dotfiles.zen.containers` entry new tabs open in.";
      };
      pins = mkOption {
        type = types.attrsOf types.anything;
        default = { };
        description = "Passed to `programs.zen-browser.profiles.default.spaces.<name>.pins`.";
      };
      theme = mkOption {
        type = types.nullOr types.anything;
        default = null;
        description = "Passed to `programs.zen-browser.profiles.default.spaces.<name>.theme`.";
      };
    };
  };
in
{
  imports = [ inputs.zen-browser.homeModules.beta ];

  options.dotfiles.zen = {
    enable = lib.mkEnableOption "Zen Browser" // {
      # Only GUI hosts import this file (through modules/home/programs.nix);
      # the headless profiles in hosts/devbox* and hosts/devcontainer do not.
      default = true;
    };
    accent = mkOption {
      type = types.str;
      default = "Mauve";
      description = "Catppuccin accent; the flavor follows lib/theme.";
    };
    containers = mkOption {
      type = types.attrsOf (types.submodule containerModule);
      default = { };
      description = "Containers, by name.";
    };
    spaces = mkOption {
      type = types.attrsOf (types.submodule spaceModule);
      default = { };
      description = "Spaces, by name.";
    };
    extraExtensions = mkOption {
      type = types.attrsOf types.str;
      default = { };
      example = {
        "addon@darkreader.org" = "darkreader";
      };
      description = "Extensions to force-install, by extension ID, as their addons.mozilla.org slug.";
    };
    containersForce = mkOption {
      type = types.bool;
      # Zen replaces the containers.json symlink on every launch, so without
      # force the next switch backs it up once and then refuses to clobber the
      # backup. Containers live here, not in the UI.
      default = true;
      description = "Replace containers.json, dropping containers made in the UI.";
    };
    spacesForce = mkOption {
      type = types.bool;
      default = false;
      description = "Delete spaces not declared here, including ones made in the UI.";
    };
  };

  config = lib.mkMerge [
    {
      # Field-level mkDefault, so a host tweaks one field with a plain definition.
      dotfiles.zen = {
        containers = {
          Personal = {
            id = mkDefault 1;
            color = mkDefault "purple";
            icon = mkDefault "fingerprint";
          };
          Work = {
            id = mkDefault 2;
            color = mkDefault "blue";
            icon = mkDefault "briefcase";
          };
        };
        spaces = {
          Personal = {
            position = mkDefault 1000;
            icon = mkDefault "🏠";
            container = mkDefault "Personal";
          };
          Work = {
            position = mkDefault 2000;
            icon = mkDefault "💼";
            container = mkDefault "Work";
          };
        };
      };
    }

    (lib.mkIf cfg.enable {
      assertions = [
        {
          assertion = danglingSpaces == { };
          message = "dotfiles.zen.spaces: ${
            lib.concatStringsSep ", " (
              lib.mapAttrsToList (n: s: "${n} names container \"${s.container}\"") danglingSpaces
            )
          }, which is not an enabled dotfiles.zen.containers entry.";
        }
      ];

      programs.zen-browser = {
        enable = true;

        # Keep the upstream code signature: "wrapped" edits the .app, which
        # breaks the 1Password integration, Touch ID and Gatekeeper.
        darwin.packageMode = "signed";
        # Policies go to this defaults domain, since signed mode cannot write
        # them inside the bundle.
        darwinDefaultsId = "app.zen-browser.zen";

        policies =
          lib.mapAttrs (_: mkDefault) {
            DisableTelemetry = true;
            DisableFirefoxStudies = true;
            DisablePocket = true;
            DisableAppUpdate = true; # Nix updates it.
            # 1Password fills passwords; Zen's own manager stays off.
            PasswordManagerEnabled = false;
            OfferToSaveLogins = false;
          }
          // {
            ExtensionSettings = lib.mapAttrs (_: slug: {
              installation_mode = mkDefault "force_installed";
              install_url = mkDefault (amo slug);
            }) extensions;
            "3rdparty".Extensions."uBlock0@raymondhill.net".toOverwrite.filterLists = mkDefault [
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

          presets = {
            betterfox.enable = mkDefault true;
            catppuccin = {
              enable = mkDefault true;
              flavor = mkDefault (capitalize theme.flavor);
              accent = mkDefault cfg.accent;
            };
          };

          settings = lib.mapAttrs (_: mkDefault) {
            "browser.contentblocking.category" = "strict";
            # DNS over HTTPS only (mode 3: no plain DNS fallback), via Quad9.
            "network.trr.mode" = 3;
            "network.trr.uri" = "https://dns.quad9.net/dns-query";
            "network.trr.custom_uri" = "https://dns.quad9.net/dns-query";
            "signon.rememberSignons" = false;
          };

          containersForce = mkDefault cfg.containersForce;
          containers = lib.mapAttrs (
            _: c:
            lib.mapAttrs (_: mkDefault) {
              inherit (c) id color icon;
            }
          ) containers;

          spacesForce = mkDefault cfg.spacesForce;
          spaces = lib.mapAttrs (
            _: s:
            lib.mapAttrs (_: mkDefault) (
              {
                inherit (s) position icon pins;
                container = if s.container == null then null else containers.${s.container}.id or null;
              }
              // lib.optionalAttrs (s.theme != null) { inherit (s) theme; }
            )
          ) spaces;
        };
      };
    })
  ];
}
