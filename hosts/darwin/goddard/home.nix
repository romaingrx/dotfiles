{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  master = import inputs.nixpkgs-master {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = pkg: lib.getName pkg == "antigravity-cli";
  };
  inherit (config.home) homeDirectory;
in
{
  # Google's successor to gemini-cli, which no longer serves free or AI Pro/Ultra accounts.
  home.packages = [ master.antigravity-cli ];

  dotfiles.backup = {
    enable = true;
    paths = [
      "${homeDirectory}/Library/Mobile Documents/com~apple~CloudDocs/personal"
      "${homeDirectory}/Documents/dev"
      "${homeDirectory}/Library/Application Support/finboard/backup"
    ];
    # Work repositories: company code stays out of a personal backup.
    exclude = [ "${homeDirectory}/Documents/dev/job-applications/trajectory-labs/dev" ];
  };
}
