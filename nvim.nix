# The baseline editor: nvim/init.lua, nvim's own features, oil and gitsigns. Language servers and
# more come from each project.
{ pkgs, ... }:
{
  programs.neovim = {
    enable = true;
    package = import ./nvim/package.nix pkgs;
    defaultEditor = true;
    withNodeJs = false;
    withPython3 = false;
    withRuby = false;
    plugins = [
      pkgs.vimPlugins.oil-nvim
      pkgs.vimPlugins.nvim-lspconfig
      pkgs.vimPlugins.gitsigns-nvim
      # Each parser with the queries made for it, one version for both. nvim brings c, lua,
      # markdown, query, vim and vimdoc itself
      (pkgs.vimPlugins.nvim-treesitter.withPlugins (
        g: with g; [
          bash
          css
          fish
          html
          javascript
          json
          nix
          python
          rust
          sql
          swift
          toml
          tsx
          typescript
          yaml
        ]
      ))
    ];
    initLua = builtins.readFile ./nvim/init.lua;
  };
  xdg.configFile."nvim/colors/terminal.lua".source = ./nvim/colors/terminal.lua;
  xdg.configFile."nvim/plugin/agent.lua".source = ./nvim/plugin/agent.lua;
}
