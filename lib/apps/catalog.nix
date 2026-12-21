# What each app is: its category and how each platform identifies it. Facts
# only; preferences live in ./defaults.nix and placement in the window manager.
#
#   category  what kind of app it is (terminal, browser, ...); on macOS this
#             picks its AeroSpace workspace
#             (modules/darwin/services/aerospace/default.nix)
#   bundleId  macOS app id
#   bin       Linux command
#   desktop   Linux desktop file
#   run       macOS AppleScript that runs a command in a new terminal window
{
  ghostty = {
    category = "terminal";
    bundleId = "com.mitchellh.ghostty";
    bin = "ghostty";
    run = ./run/ghostty.applescript;
  };
  terminal-app = {
    category = "terminal";
    bundleId = "com.apple.Terminal";
    run = ./run/terminal-app.applescript;
  };
  neovim = {
    category = "editor";
    bundleId = "com.romaingrx.neovim";
  };
  cursor = {
    category = "editor";
    bundleId = "com.todesktop.230313mzl4w4u92";
  };

  arc = {
    category = "browser";
    bundleId = "company.thebrowser.Browser";
  };
  zen = {
    category = "browser";
    bundleId = "app.zen-browser.zen";
    # The zen-browser flake's beta package names both after its variant.
    bin = "zen-beta";
    desktop = "zen-beta.desktop";
  };
  firefox = {
    category = "browser";
    bundleId = "org.mozilla.firefox";
    bin = "firefox";
    desktop = "firefox.desktop";
  };
  chrome = {
    category = "browser";
    bundleId = "com.google.Chrome";
  };
  safari = {
    category = "browser";
    bundleId = "com.apple.Safari";
  };
  duckduckgo = {
    category = "browser";
    bundleId = "com.duckduckgo.macos.browser";
  };

  mail = {
    category = "social";
    bundleId = "com.apple.Mail";
  };
  slack = {
    category = "social";
    bundleId = "com.tinyspeck.slackmacgap";
  };
  signal = {
    category = "social";
    bundleId = "org.whispersystems.signal-desktop";
  };

  obsidian = {
    category = "notes";
    bundleId = "md.obsidian";
  };
  notion = {
    category = "notes";
    bundleId = "notion.id";
  };
  granola = {
    category = "notes";
    bundleId = "com.granola.app";
  };
  linear = {
    category = "tasks";
    bundleId = "com.linear";
  };
  claude = {
    category = "agent";
    bundleId = "com.anthropic.claudefordesktop";
  };
  herdr = {
    category = "agent";
    bundleId = "dev.herdr.app";
  };
  codex = {
    category = "agent";
    bundleId = "com.openai.codex";
  };
  orbstack = {
    category = "dev";
    bundleId = "dev.kdrag0n.MacVirt";
  };
  onepassword = {
    category = "passwords";
    bundleId = "com.1password.1password";
  };
  finder = {
    category = "utility";
    bundleId = "com.apple.finder";
  };

  spotify = {
    category = "music";
    bundleId = "com.spotify.client";
  };
}
