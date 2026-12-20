# yazi, a file manager in the terminal.
# - On a Mac, Space opens Finder's Quick Look (toolkits' quicklook) on the selected files, or the
#   hovered one, as Finder does; selecting a file moves from Space to i
# - git.yazi reads each folder's git status and puts a sign at the far end of the row; init.lua
#   dims the names .gitignore leaves out, as Finder dims hidden files (tests/yazi.rs runs it)
toolkits:
{ lib, pkgs, ... }:
let
  quicklook = toolkits.packages.${pkgs.stdenv.hostPlatform.system}.quicklook;
in
{
  programs.yazi = {
    enable = true;
    plugins.git = {
      package = pkgs.yaziPlugins.git;
      setup = true;
    };
    # Written after the plugins' setup calls
    initLua = ./yazi/init.lua;
    # An ignored name and its sign are faint, no color: the terminal draws faint text at half
    # opacity, as Finder draws hidden files, in whichever theme is on, light or dark
    theme.git.ignored.dim = true;
    settings.plugin.prepend_fetchers = map (url: {
      inherit url;
      run = "git";
      group = "git";
    }) [ "*" "*/" ];
    keymap.mgr.prepend_keymap = lib.optionals pkgs.stdenv.hostPlatform.isDarwin [
      {
        on = "<Space>";
        run = "shell '${quicklook}/bin/quicklook %s'";
        desc = "Quick Look the selected files";
      }
      {
        on = "i";
        run = [
          "toggle"
          "arrow 1"
        ];
        desc = "Toggle the current selection state";
      }
    ];
  };
}
