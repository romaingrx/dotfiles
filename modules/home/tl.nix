{
  lib,
  pkgs,
  inputs,
  ...
}:
let
  master = import inputs.nixpkgs-master {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = pkg: lib.getName pkg == "claude-code";
  };
in
{
  home.packages = [
    pkgs.awscli2
    pkgs.bun
    pkgs.google-cloud-sdk
    pkgs.jujutsu
    pkgs.sentry-cli
    (pkgs.callPackage ../../pkgs/anthropic-cli.nix { })
    (pkgs.callPackage ../../pkgs/datadog-pup.nix { })
    master.claude-code
  ];

  programs.gh = {
    enable = true;
    package = master.gh;
    gitCredentialHelper.enable = true;
  };

  programs.git.includes = [ { path = "~/.config/git/work.gitconfig"; } ];
}
