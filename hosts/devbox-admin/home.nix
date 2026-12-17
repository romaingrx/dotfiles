# Trajectory Labs admin dev box.
_: {
  imports = [ ../devbox/home.nix ];

  dotfiles.envoy.machineId = "devbox-romain";
  dotfiles.deltaRunner.name = "admin-devbox";
}
