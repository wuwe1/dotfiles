# Ghostty, the terminal. On a Mac the program comes from its own installer, elsewhere from nixpkgs;
# which shell it starts is the machine's: settings.command.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  options.dotfiles.checkout = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/repos/dotfiles";
    description = "Where this repository is checked out. The Ghostty theme links into it, so a theme picked is a change to commit here.";
  };
  config = {
    programs.ghostty = {
      enable = true;
      package = lib.mkDefault (if pkgs.stdenv.hostPlatform.isDarwin then null else pkgs.ghostty);
      # Ghostty brings its shell integration into the shell it starts
      enableBashIntegration = false;
      enableZshIntegration = false;
      enableFishIntegration = false;
      settings = {
        # The monospace font, this flake's ioskeley, installed by the machine (fonts.packages): Ioskeley
        # Mono's Term build, whose ambiguous-width characters take one cell. Nerd Font icons come built
        # into Ghostty
        font-family = "Ioskeley Mono Term";
        font-size = 11;
        # Han characters, CJK punctuation and full-width forms in a Simplified Chinese font: left to
        # the system's fallback a Mac may pick a Japanese one, and some characters take Japanese
        # forms. LXGW WenKai, a kai (brush) style, this flake's lxgw-wenkai-mono, installed by the machine too; Ghostty sizes it to
        # the primary font's cells (since 1.2)
        font-codepoint-map = map (r: "${r}=LXGW WenKai Mono") [
          "U+4E00-U+9FFF"
          "U+3000-U+303F"
          "U+FF00-U+FFEF"
        ];
        # The theme: ghostty/theme, linked below. Not Ghostty's "Claude": its 16 colors sit one
        # slot off (red is green, blue is purple, darkgray is orange), so every program's colors
        # mean the wrong thing. "Claude Light" has the same background and text, colors in place
        config-file = "?theme";
        window-padding-x = 4;
        window-padding-y = 4;
        unfocused-split-opacity = 0.9;
        macos-option-as-alt = true;
        # Installs Ghostty's terminfo on a host the first time you ssh to it
        shell-integration-features = "ssh-terminfo";
        keybind = [
          "ctrl+left_bracket=text:\\x1b"
          "alt+shift+h=goto_split:left"
          "alt+shift+j=goto_split:down"
          "alt+shift+k=goto_split:up"
          "alt+shift+l=goto_split:right"
        ];
      };
    };
    # A link into the checkout, not a store copy: a theme picker writes the line through it and
    # Ghostty reloads, with no switch
    xdg.configFile."ghostty/theme".source =
      config.lib.file.mkOutOfStoreSymlink "${config.dotfiles.checkout}/ghostty/theme";
  };
}
