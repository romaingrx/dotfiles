{ pkgs, ... }:
{
  # brobot-only CLI packages (auto-imported by mkSystem when present).
  home.packages = with pkgs; [
    ffmpeg
    azure-cli
    google-cloud-sdk
  ];

  # Zen: a Client container and space instead of Work. How to override the
  # base is explained at the top of modules/home/programs/zen.nix.
  dotfiles.zen = {
    containers.Client = {
      id = 3;
      color = "orange";
      icon = "briefcase";
    };
    spaces.Client = {
      position = 2000;
      icon = "🤝";
      container = "Client";
    };
    spaces.Work.enable = false;
    containers.Work.enable = false;
  };
}
