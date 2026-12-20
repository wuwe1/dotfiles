# git and gh as this person works with them. Who commits (user.name, user.email) is set by whoever
# uses the module: an address is not for a public repository.
{ pkgs, ... }:
{
  programs.git = {
    enable = true;
    ignores = [
      ".DS_Store"
      "._*"
      "*~"
      "*.swp"
      "*.swo"
      ".idea/"
      ".vscode/"
      ".env"
      ".env.local"
      "**/.claude/settings.local.json"
    ];
    settings = {
      # delta pages git's diffs; it is not on PATH, only here
      core.pager = "${pkgs.delta}/bin/delta";
      interactive.diffFilter = "${pkgs.delta}/bin/delta --color-only";
      # No dark or light: delta asks the terminal and follows its theme
      delta = {
        navigate = true;
        side-by-side = true;
        line-numbers = true;
      };
      push.default = "current";
      push.autoSetupRemote = true;
      pull.rebase = true;
      rebase.autoSquash = true;
      rebase.autoStash = true;
      rerere.enabled = true;
      diff.algorithm = "histogram";
      diff.colorMoved = "default";
      init.defaultBranch = "main";
      merge.conflictstyle = "zdiff3";
    };
  };
  # Also makes gh git's credential helper for GitHub, by its store path
  programs.gh = {
    enable = true;
    settings = {
      git_protocol = "https";
      aliases.co = "pr checkout";
    };
  };
}
