{
  description = "";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.05";
    # Only for packages that must be newer than nixos-unstable (k3s on dragon).
    nixpkgs-master.url = "github:nixos/nixpkgs/master";

    nur.url = "github:nix-community/NUR";
    systems.url = "github:nix-systems/default";

    home-manager = {
      url = "github:nix-community/home-manager";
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

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    llm-agents = {
      url = "github:numtide/llm-agents.nix";
    };

    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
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

        dragon-tail = nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs outputs rootPath;
          };
          modules = [
            inputs.disko.nixosModules.disko
            ./hosts/dragon-tail/config.nix
          ];
        };

        dog = nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs outputs rootPath;
          };
          modules = [
            inputs.disko.nixosModules.disko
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
