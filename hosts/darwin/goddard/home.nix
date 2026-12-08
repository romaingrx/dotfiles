{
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
in
{
  # Google's successor to gemini-cli, which no longer serves free or AI Pro/Ultra accounts.
  home.packages = [ master.antigravity-cli ];
}
