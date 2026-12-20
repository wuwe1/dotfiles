# fish as the shell to type in: its prompt, abbreviations and functions, with zoxide and fzf. Which
# shell a terminal starts and what PATH holds is the machine's.
{ lib, pkgs, ... }:
{
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      set -g fish_greeting
      set -g __fish_git_prompt_showdirtystate 1
      set -g __fish_git_prompt_showuntrackedfiles 1
      set -g __fish_git_prompt_showupstream informative
      set -g __fish_git_prompt_char_upstream_ahead '↑'
      set -g __fish_git_prompt_char_upstream_behind '↓'
    '';
    shellAbbrs = {
      gst = "git status";
      gp = "git push";
      ga = "git add";
      gl = "git pull";
      gcl = "git clone --recurse-submodules";
      lg = ", lazygit";
      vi = "nvim";
      l = "ls -laht";
      yolo = "claude --dangerously-skip-permissions";
    };
    functions = {
      # Where you are (the repo and the path in it), git state, a devShell, a slow last command;
      # then ❯, red when that command failed. Colors are the terminal theme's.
      fish_prompt = ''
        set -l last $status
        set -l root (git rev-parse --show-toplevel 2>/dev/null)
        set -l where (prompt_pwd)
        if test -n "$root"
            set where (path basename $root)(string replace -- $root "" $PWD)
        end
        echo
        echo -n -s (set_color --bold blue) $where (set_color normal)
        echo -n -s (set_color purple) (fish_vcs_prompt ' %s') (set_color normal)
        set -q IN_NIX_SHELL; and echo -n -s (set_color cyan) ' nix' (set_color normal)
        test $CMD_DURATION -ge 2000; and echo -n -s (set_color yellow) ' ' (math -s1 $CMD_DURATION / 1000) s (set_color normal)
        echo
        test $last -eq 0; and set_color green; or set_color red
        echo -n '❯ '
        set_color normal
      '';
    }
    // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
      manb = {
        description = "Open a man page in the browser";
        body = ''
          set -l page (man -w $argv); or return
          set -l html (mktemp -t man).html
          mandoc -T html $page >$html; and open $html
        '';
      };
    };
  };
  programs.zoxide.enable = true;
  programs.fzf = {
    enable = true;
    # Ctrl-R shows the date, not the Unix time it shows by default; Alt-T still cycles the columns
    historyWidget.options = [ "--with-nth=1,3.." ];
  };
}
