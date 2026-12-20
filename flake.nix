{
  description = "dotfiles: one person's editor, shell and desktop, for any machine";
  # A flake that uses these modules makes them follow its own nixpkgs and home-manager
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/c555305170f8bdcc9d420912c04cdf3d6d61d08c";
  inputs.home-manager.url = "github:nix-community/home-manager/f06f91ad43ac40f9919a32d671feff3777260870";
  inputs.home-manager.inputs.nixpkgs.follows = "nixpkgs";
  # Tools fit for anyone (github.com/wuwe1/toolkits): yazi's Quick Look
  inputs.toolkits.url = "github:wuwe1/toolkits";
  inputs.toolkits.inputs.nixpkgs.follows = "nixpkgs";
  outputs =
    {
      nixpkgs,
      home-manager,
      toolkits,
      ...
    }:
    let
      systems = [
        "aarch64-darwin"
        "x86_64-linux"
      ];
      each = nixpkgs.lib.genAttrs systems;
    in
    {
      homeManagerModules = {
        nvim = ./nvim.nix;
        shell = ./shell.nix;
        git = ./git.nix;
        claude = ./claude.nix;
        yazi = import ./yazi.nix toolkits;
        ghostty = ./ghostty.nix;
        hyprland = ./hyprland.nix;
        herdr = ./herdr.nix;
      };

      # The fonts the modules ask for by name; the machine installs them (fonts.packages)
      packages = each (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          ioskeley = pkgs.callPackage ./fonts/ioskeley.nix { };
          lxgw-wenkai-mono = pkgs.callPackage ./fonts/lxgw-wenkai-mono.nix { };
        }
      );

      # What tests/ runs: the modules in the home of no one in particular
      homeConfigurations = nixpkgs.lib.listToAttrs (
        map (system: {
          name = "test-${system}";
          value = home-manager.lib.homeManagerConfiguration {
            pkgs = nixpkgs.legacyPackages.${system};
            modules = [
              ./nvim.nix
              ./shell.nix
              ./git.nix
              ./claude.nix
              (import ./yazi.nix toolkits)
              ./ghostty.nix
              ./herdr.nix
              {
                home.username = "test";
                home.homeDirectory = if nixpkgs.lib.hasSuffix "darwin" system then "/Users/test" else "/home/test";
                home.stateVersion = "26.05";
              }
            ]
            ++ nixpkgs.lib.optional (nixpkgs.lib.hasSuffix "linux" system) ./hyprland.nix;
          };
        }) systems
      );

      devShells = each (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShell {
            packages = [
              pkgs.cargo
              pkgs.rustc
              pkgs.rustfmt
              pkgs.clippy
              pkgs.gitleaks # ./check
              pkgs.powershell # tests/windows.rs parses windows/*.ps1
            ];
          };
        }
      );
    };
}
