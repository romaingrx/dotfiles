{ lib, pkgs, ... }:
let
  theme = import ../../../lib/theme;
  p = theme.palette;
  argb = alpha: hex: "0x${alpha}${hex}";
in
{
  # Sourced by config/sketchybar/colors.sh.
  xdg.configFile."theme/sketchybar.sh" = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
    text = lib.toShellVars (
      # THEME_<ROLE>, the bar-wide meanings shared with waybar.
      theme.roleVars (argb "ff")
      // {
        WHITE = argb "ff" p.text;
        RED = argb "ff" p.red;
        GREEN = argb "ff" p.green;
        BLUE = argb "ff" p.blue;
        YELLOW = argb "ff" p.yellow;
        MAGENTA = argb "ff" p.mauve;
        GREY = argb "ff" p.overlay2;
        TRANSPARENT = argb "00" p.base;
        # Tinted just enough, under the blur, for the text to read on any
        # wallpaper. sketchybar shadows are sharp offset copies, not glows.
        BAR_BG = argb "40" p.base;
        STATUS_BG = argb "22" p.base;
        POPUP_BG = argb "70" p.base;
        SPACE_INITIAL_BG = argb "44" p.text;
        SPACE_FOCUSED_BG = argb "55" p.text;
        SPACE_VISIBLE_BG = argb "22" p.text;
        MODE_BG = argb "24" p.mauve;
        DEFAULT_ICON_COLOR = argb "ff" p.text;
        DEFAULT_LABEL_COLOR = argb "ff" p.text;
        FONT = theme.font.family;
        NERD_FONT = theme.font.family;
      }
    );
  };
}
