# Static settings live in aerospace.toml. Workspaces, their keys and where each
# app goes are built here from lib/apps, so onboarding an app is one catalog
# entry with a category.
{ pkgs }:
let
  inherit (pkgs) lib;
  apps = import ../../../../lib/apps;
  toml = lib.importTOML ./aerospace.toml;
  aerospace = lib.getExe pkgs.aerospace;

  # Each gets alt-<key> to focus it and alt-shift-<key> to move a window there.
  workspaces = [
    "1"
    "2"
    "3"
    "4"
    "5"
    "6"
    "7"
    "8"
    "9"
    "B"
    "C"
    "M"
    "U"
    "S"
  ];

  # Where each app category goes. A catalog category missing here fails the build.
  categories = {
    agent = "1";
    tasks = "2";
    passwords = "3";
    browser = "B";
    terminal = "C";
    editor = "C";
    dev = "C";
    music = "M";
    notes = "U";
    utility = "U";
    social = "S";
  };

  # Apps missing from the catalog are placed by the category their developer
  # declares (LSApplicationCategoryType). Vague ones such as productivity or
  # utilities (1Password, Calculator) are left out: those apps stay where they open.
  appleCategories = {
    developer-tools = "dev";
    social-networking = "social";
    business = "social";
    music = "music";
  };

  workspaceOf =
    category:
    categories.${category} or (throw "lib/apps: no AeroSpace workspace for category '${category}'");

  open = app: "exec-and-forget open -b ${app.bundleId}";
  toWorkspace = app: {
    "if".app-id = app.bundleId;
    run = "move-node-to-workspace ${workspaceOf app.category}";
  };
  placed = lib.filterAttrs (_: app: app ? bundleId) apps.catalog;

  keys = lib.listToAttrs (
    lib.concatMap (ws: [
      (lib.nameValuePair "alt-${lib.toLower ws}" "workspace ${ws}")
      (lib.nameValuePair "alt-shift-${lib.toLower ws}" [
        "move-node-to-workspace ${ws}"
        "workspace ${ws}"
      ])
    ]) workspaces
  );

  cases = lib.concatStringsSep "\n" (
    lib.mapAttrsToList (
      type: category: "public.app-category.${type}) ws=${workspaceOf category} ;;"
    ) appleCategories
  );
  fallback = pkgs.writeShellScript "aerospace-place" ''
    id=$AEROSPACE_WINDOW_ID
    bundle=$(${aerospace} list-windows --all --format '%{window-id}|%{app-bundle-path}' |
      /usr/bin/awk -F'|' -v id="$id" '$1 == id { print $2; exit }')
    [ -n "$bundle" ] || exit 0
    case $(/usr/bin/plutil -extract LSApplicationCategoryType raw -o - "$bundle/Contents/Info.plist" 2>/dev/null) in
      ${cases}
      *) exit 0 ;;
    esac
    ${aerospace} move-node-to-workspace --window-id "$id" "$ws"
  '';
in
assert lib.all (ws: lib.elem ws workspaces) (lib.attrValues categories);
{
  enable = true;
  package = pkgs.aerospace;
  settings = lib.recursiveUpdate toml {
    persistent-workspaces = workspaces;
    mode.main.binding = keys // {
      alt-shift-t = open apps.terminal;
      alt-shift-d = open apps.browser.darwin;
    };
    # One-offs from aerospace.toml first, so a floated popup (1Password Quick
    # Access) is not moved along with its app.
    on-window-detected =
      toml.on-window-detected
      ++ map toWorkspace (lib.attrValues placed)
      ++ [
        {
          "if".during-aerospace-startup = false;
          run = "exec-and-forget ${fallback}";
        }
      ];
  };
}
