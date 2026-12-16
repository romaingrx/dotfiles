{
  pkgs,
  lib,
  config,
  dotfilesPath,
  ...
}:
let
  askpass = pkgs.writeShellScriptBin "askpass" ''
    /usr/bin/osascript -e 'Tell application "System Events" to display dialog "'"$1"'" default answer "" with hidden answer' -e 'text returned of result'
  '';
in
lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
  # Copy Home Manager's apps (Zen) into ~/Applications/Home Manager Apps instead
  # of symlinking them: Spotlight, Raycast and Launchpad skip symlinked apps.
  # This is Home Manager's default from stateVersion 25.11 on.
  targets.darwin = {
    copyApps.enable = true;
    linkApps.enable = false;
  };

  home = {
    packages = [ askpass ];
    sessionVariables = {
      SUDO_ASKPASS = "${askpass}/bin/askpass";
    };
    sessionPath = [ "$HOME/.local/bin" ];
    # The MAS Tailscale app bundles the CLI but never links it onto PATH.
    shellAliases.tailscale = "/Applications/Tailscale.app/Contents/MacOS/Tailscale";
    file.".config/sketchybar".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfilesPath}/config/sketchybar";
  };
}
