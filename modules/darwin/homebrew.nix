{ config, ... }:
{
  # Install and manage Homebrew itself so a fresh host needs no manual brew
  # install; autoMigrate adopts an existing install (e.g. goddard).
  nix-homebrew = {
    enable = true;
    user = config.system.primaryUser;
    autoMigrate = true;
  };

  homebrew = {
    enable = true;
    global = { };
    onActivation = {
      cleanup = "uninstall";
      autoUpdate = false;
      upgrade = false;
    };

    # No Mac App Store apps — avoids requiring an App Store sign-in on a new host.
    masApps = { };
    taps = [ ];

    casks = [
      # FiraCode Nerd Font is installed from lib/theme via
      # modules/fonts.nix (pkgs.nerd-fonts.fira-code), so no cask is needed.
      "sf-symbols"
      "firefox"
      "spotify"
      # Daily-driver GUI apps. All ship a built-in updater (auto_updates), so
      # Homebrew only bootstraps them and onActivation.upgrade stays off.
      "1password"
      # TODO: drop once Arc's data is exported to Zen (Arc shuts down on
      # 22 Dec 2026). With cleanup = "uninstall", removing this line deletes
      # Arc on the next switch.
      "arc"
      "claude"
      "ghostty"
      "linear"
      "obsidian"
      "raycast"
      "slack"
      # Standalone, self-updating Tailscale GUI — replaces the Mac App Store
      # version so a fresh host needs no App Store sign-in. Same /Applications path.
      "tailscale-app"
    ];
    brews = [ ];
  };
}
