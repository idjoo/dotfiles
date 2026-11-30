{
  description = "";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.05";

    nur.url = "github:nix-community/NUR";
    systems.url = "github:nix-systems/default";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    stylix = {
      url = "github:danth/stylix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nixvim = {
      url = "github:nix-community/nixvim";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    xremap = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    mcp-hub = {
      url = "github:ravitemer/mcp-hub";
    };

    mcphub-nvim = {
      url = "github:ravitemer/mcphub.nvim";
    };

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    zen-browser = {
      url = "github:0xc000022070/zen-browser-flake/beta";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    codex-desktop-linux = {
      url = "github:ilysenko/codex-desktop-linux";
    };

    serena = {
      url = "github:oraios/serena";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    herdr = {
      url = "github:herdrdev/herdr";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    net-merge = {
      url = "github:rohit267/net-merge";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nix-darwin,
      systems,
      ...
    }@inputs:
    let
      inherit (self) outputs;

      lib = nixpkgs.lib;
      pkgsFor = lib.genAttrs (import systems) (
        system:
        import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            allowUnfreePredicate = (pkg: true);
          };
          overlays = [
            (import ./overlays { inherit inputs; }).additions
            (import ./overlays { inherit inputs; }).modifications
            (import ./overlays { inherit inputs; }).stable-packages
            (import ./overlays { inherit inputs; }).llm-agents
            (import ./overlays { inherit inputs; }).nur
          ];
        }
      );
      forEachSystem = f: lib.genAttrs (import systems) (system: f pkgsFor.${system});
      rootPath = ./.;
    in
    {
      lib = {
        username = "idjo";
      };

      packages = forEachSystem (pkgs: import ./pkgs pkgs);
      formatter = forEachSystem (pkgs: pkgs.nixfmt);
      overlays = import ./overlays { inherit inputs; };

      nixosModules = import ./modules/nixos;
      homeModules.imports = [ ./modules/home-manager ];
      darwinModules = import ./modules/darwin;

      nixosConfigurations = {
        dragon = nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs outputs rootPath;
          };
          modules = [
            inputs.disko.nixosModules.disko
            ./hosts/dragon/config.nix
          ];
        };

        dog = nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs outputs rootPath;
          };
          modules = [
            inputs.disko.nixosModules.disko
            inputs.net-merge.nixosModules.default
            ./hosts/dog/config.nix
          ];
        };
      };

      # Standalone Home Manager configurations for `nh home switch`
      homeConfigurations = {
        # NixOS hosts (Linux)
        "idjo@dragon" = inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = pkgsFor.aarch64-linux;
          extraSpecialArgs = {
            inherit inputs outputs rootPath;
            hostName = "dragon";
          };
          modules = [
            ./hosts/dragon/home.nix
          ];
        };

        "idjo@dog" = inputs.home-manager.lib.homeManagerConfiguration {
          pkgs = pkgsFor.x86_64-linux;
          extraSpecialArgs = {
            inherit inputs outputs rootPath;
            hostName = "dog";
          };
          modules = [
            ./hosts/dog/home.nix
          ];
        };

      };
    };
}
