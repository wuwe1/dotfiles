# A Hyprland desktop as this person uses it: its config, the wallpaper, idle, Waybar and kitty.
# Hyprland itself, the login screen, sound and input methods are the machine's (they need root), and
# so are its fonts: Ioskeley Mono Term and LXGW WenKai Mono, this flake's packages.
{ pkgs, ... }:
let
  wallpaper = pkgs.nixos-artwork.wallpapers.nineish-catppuccin-mocha.gnomeFilePath;
in
{
  xdg.configFile."hypr/hyprland.lua".source = ./hyprland/hyprland.lua;

  home.packages = [
    pkgs.hyprpaper
    pkgs.hypridle
  ];
  # Ten idle minutes end the session and return to the login screen, like Super+M
  xdg.configFile."hypr/hypridle.conf".text = ''
    listener {
      timeout = 600
      on-timeout = command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'
    }
  '';
  xdg.configFile."hypr/hyprpaper.conf".text = ''
    splash = false
    wallpaper {
      monitor =
      path = ${wallpaper}
      fit_mode = cover
    }
  '';

  # A machine adds modules of its own to modules-right (lists here are joined)
  programs.waybar = {
    enable = true;
    settings.main = {
      position = "top";
      height = 30;
      modules-left = [ "hyprland/workspaces" ];
      modules-center = [ "clock" ];
      modules-right = [
        "pulseaudio"
        "network"
        "tray"
      ];
      clock.format = "{:%m-%d %a %H:%M}";
      pulseaudio = {
        format = "vol {volume}%";
        format-muted = "muted";
        on-click = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
      };
      network = {
        format-ethernet = "{ipaddr}";
        format-disconnected = "offline";
      };
    };
    style = ./hyprland/waybar.css;
  };

  programs.kitty = {
    enable = true;
    font.name = "Ioskeley Mono Term";
    font.size = 12;
    # Chinese in a Simplified Chinese font, as in Ghostty (ghostty.nix)
    settings.symbol_map = "U+4E00-U+9FFF,U+3000-U+303F,U+FF00-U+FFEF LXGW WenKai Mono";
  };
}
