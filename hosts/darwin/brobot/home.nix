{ pkgs, ... }:
{
  # brobot-only CLI packages (auto-imported by mkSystem when present).
  home.packages = with pkgs; [
    ffmpeg
    azure-cli
    google-cloud-sdk
  ];

  # Zen: the base in modules/home/programs/zen.nix, changed for this host.
  #   - add: define a new entry; give a container an id no other one uses, and
  #     never change it afterwards (its cookies are stored under it)
  #   - remove: `<entry>.enable = false;`
  #   - tweak: set the field, e.g. `spaces.Personal.icon = "🏡";` (no mkForce)
  #   - anything else: set `programs.zen-browser.*` directly, e.g.
  #       programs.zen-browser.profiles.default.settings."browser.startup.page" = 3;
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
