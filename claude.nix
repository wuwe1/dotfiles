# Claude Code's instructions for every project, and the skills written here. The program installs
# and updates itself (in ~/.local/bin), so no package. claude/settings.json is where its settings
# start: Claude Code rewrites that file itself (/model, /config, /plugin), so a machine copies this
# one in where there is none, and does not link it.
{ lib, ... }:
{
  # Codex works by the same instructions
  home.file.".codex/AGENTS.md".source = ./claude/CLAUDE.md;
  programs.claude-code = {
    enable = true;
    package = lib.mkDefault null;
    context = ./claude/CLAUDE.md;
    # One link per skill: skills/synced, which Claude Code fills from the account, stays its own.
    # Both are others' work under the MIT license, kept beside each as LICENSE: show-me from
    # github.com/humanlayer/skills (bba9d13, here without disable-model-invocation, so Claude may
    # choose it), socratic-tutor from github.com/janestreet/agent_skills (7c6715c)
    skills = {
      show-me = ./claude/skills/show-me;
      socratic-tutor = ./claude/skills/socratic-tutor;
    };
  };
}
