# Claude Code's instructions for every project, and the skills written here. The program installs
# and updates itself (in ~/.local/bin), so no package; its settings.json it rewrites itself.
{ lib, ... }:
{
  programs.claude-code = {
    enable = true;
    package = lib.mkDefault null;
    context = ./claude/CLAUDE.md;
    # One link per skill: skills/synced, which Claude Code fills from the account, stays its own
    skills = {
      show-me = ./claude/skills/show-me;
      socratic-tutor = ./claude/skills/socratic-tutor;
    };
  };
}
