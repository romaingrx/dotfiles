# Zen Browser, the default browser (lib/apps), through the zen-browser flake's
# Home Manager module. Only GUI hosts import this file; the headless profiles
# (devbox*, devcontainer) do not. A host changes anything here by setting
# `programs.zen-browser.*` in its home.nix: the values below are defaults.
#
# Spaces and containers are not declared: they are made in Zen and kept per
# machine. A space declared here would get its container reset on every switch.
#
# Zen follows the OS light/dark appearance, as Ghostty does: Catppuccin Latte
# when light, Mocha when dark. The flake's own `presets.catppuccin` is not used,
# because it installs one flavor and forces Zen to that flavor's scheme.
{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  inherit (lib) mkDefault;
  defaults = lib.mapAttrs (_: mkDefault);
  zen = config.programs.zen-browser;

  # The Catppuccin revision that the flake pins for its preset.
  catppuccin = pkgs.fetchFromGitHub {
    inherit ((lib.importJSON "${inputs.zen-browser}/sources.json").addons.catppuccin)
      owner
      repo
      rev
      hash
      ;
  };
  # Each flavor's CSS sits in its own prefers-color-scheme query, so both are
  # imported and the OS appearance picks one.
  flavors = [
    "Latte"
    "Mocha"
  ];
  importFlavors =
    file: lib.concatMapStringsSep "\n" (f: ''@import "catppuccin-${f}/${file}";'') flavors;

  # Extensions to force-install, by extension ID, as their AMO slug.
  extensions = {
    "uBlock0@raymondhill.net" = "ublock-origin";
    "{d634138d-c276-4fc8-924b-40a0ea21d284}" = "1password-x-password-manager";
    "{d7742d87-e61d-4b78-b8a1-b469842139fa}" = "vimium-ff";
  };
in
{
  imports = [ inputs.zen-browser.homeModules.beta ];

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
      userChrome = mkDefault (importFlavors "userChrome.css");
      userContent = mkDefault (importFlavors "userContent.css");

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
        "zen.view.window.scheme" = 2; # Follow the OS (0 is dark, 1 is light).
      };
    };
  };

  home.file = lib.listToAttrs (
    map (
      f:
      lib.nameValuePair "${zen.profilesPath}/${zen.profiles.default.path}/chrome/catppuccin-${f}" {
        source = "${catppuccin}/themes/${f}/Mauve";
      }
    ) flavors
  );
}
