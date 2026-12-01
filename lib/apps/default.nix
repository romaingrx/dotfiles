# Apps by role. ./catalog.nix says what each app is, ./defaults.nix which ones
# you prefer and ./extensions.nix which app opens each file extension. Consumers
# read the resolved defaults below or filter the catalog by category; how apps
# are installed stays with the installer.
let
  catalog = import ./catalog.nix;
  defaults = import ./defaults.nix;
in
{
  inherit catalog;
  extensions = import ./extensions.nix;
  terminal = catalog.${defaults.terminal};
  browser = builtins.mapAttrs (_: name: catalog.${name}) defaults.browser;
}
