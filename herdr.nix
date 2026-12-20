# herdr, the terminal multiplexer the agents run in: how it looks and behaves. Which herdr, and the
# shell it starts in a pane, are the machine's: it adds to dotfiles.herdr.settings.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  toml = pkgs.formats.toml { };
in
{
  options.dotfiles.herdr.settings = lib.mkOption {
    inherit (toml) type;
    default = { };
    description = "herdr's config.toml. It keeps its sessions and sockets beside the file.";
  };
  config = {
    dotfiles.herdr.settings = {
      onboarding = false;
      # The terminal's 16 colors, as every program here uses (ghostty/theme)
      theme.name = "terminal";
    };
    xdg.configFile."herdr/config.toml".source = toml.generate "herdr-config.toml" config.dotfiles.herdr.settings;
  };
}
