# Trajectory Labs admin dev box.
_: {
  imports = [ ../devbox/home.nix ];

  dotfiles.envoy.machineId = "devbox-romain";
  dotfiles.delta.runner = "admin-devbox";
}
