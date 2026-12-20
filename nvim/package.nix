# Neovim 0.13 before nixpkgs has it: nixpkgs' own build with 0.13's source and the parsers 0.13
# bundles (cmake.deps/deps.txt at v0.13.0). Goes once nixpkgs is at 0.13: tests/nvim.rs says when.
pkgs:
let
  parser =
    url: hash:
    pkgs.fetchurl {
      inherit url;
      sha256 = hash;
    };
  parsers =
    import "${pkgs.path}/pkgs/by-name/ne/neovim-unwrapped/treesitter-parsers.nix" {
      inherit (pkgs) fetchurl;
    }
    // {
      c.src = parser "https://github.com/tree-sitter-grammars/tree-sitter-c/archive/v0.24.3.tar.gz" "1xq07a9axdbq54i2ixzf52z6fb5k2q58inwizhlfrgsljwljdz2x";
      diff.src = parser "https://github.com/tree-sitter-grammars/tree-sitter-diff/archive/v0.2.0.tar.gz" "1rkj0cdinmqj455cyqncx5p45z1ws3ldn3qk7inxk1p127yzg4k0";
      vimdoc.src = parser "https://github.com/neovim/tree-sitter-vimdoc/archive/v4.3.0.tar.gz" "1xgskl8x531hfqmym6vni5jr6sk66ydfny38qsdv5z46pyd12ijc";
      markdown.src = parser "https://github.com/tree-sitter-grammars/tree-sitter-markdown/archive/v0.5.4.tar.gz" "1b52zjkkssjck5k8cj7zy5hs83xxa9h1hp25r05i7cg7rk0y4728";
    };
in
(pkgs.neovim-unwrapped.override { treesitter-parsers = parsers; }).overrideAttrs (old: {
  version = "0.13.0";
  src = pkgs.fetchFromGitHub {
    owner = "neovim";
    repo = "neovim";
    tag = "v0.13.0";
    hash = "sha256-eV7Ur/mQdD7X5rk3MNDKn+If/b/e72tuX1P+AM25z6I=";
  };
}
# 0.13 names its desktop file org.neovim.nvim.desktop; nixpkgs' wrapper, made for 0.12, edits
# nvim.desktop on Linux and fails without it
// pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
  postInstall = (old.postInstall or "") + ''
    ln -s org.neovim.nvim.desktop $out/share/applications/nvim.desktop
  '';
})
