{
  description = "NixOS and Home Manager for dog and dragon";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-26.11";

    nur.url = "github:nix-community/NUR";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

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

    net-merge = {
      url = "github:net-merge/net-merge";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Pinned to the candidate under test on Dragon (idjo/oci-metrics#10).
    oci-metrics = {
      url = "git+https://git.idjo.cc/idjo/oci-metrics?ref=integration/oci-metrics&rev=59790d663028042a9d03155e95a5a49b9f9337aa";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      treefmt-nix,
      ...
    }@inputs:
    let
      inherit (self) outputs;

      inherit (nixpkgs) lib;
      hosts = {
        dog = "x86_64-linux";
        dragon = "aarch64-linux";
      };
      systems = lib.unique (builtins.attrValues hosts);
      pkgsFor = lib.genAttrs systems (
        system:
        import nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
          };
          overlays = [
            self.overlays.additions
            self.overlays.modifications
            self.overlays.stable-packages
            self.overlays.llm-agents
            self.overlays.nur
          ];
        }
      );
      forEachSystem = f: lib.genAttrs systems (system: f pkgsFor.${system});
      formatting = forEachSystem (pkgs: treefmt-nix.lib.evalModule pkgs ./treefmt.nix);
      rootPath = ./.;
    in
    {
      lib = {
        username = "idjo";
      };

      packages = forEachSystem (pkgs: import ./pkgs pkgs);
      formatter = lib.mapAttrs (_: fmt: fmt.config.build.wrapper) formatting;
      overlays = import ./overlays { inherit inputs; };

      nixosModules = import ./modules/nixos;
      homeModules.imports = [ ./modules/home-manager ];

      nixosConfigurations = lib.mapAttrs (
        hostName: _:
        lib.nixosSystem {
          specialArgs = { inherit inputs outputs rootPath; };
          modules = [
            inputs.disko.nixosModules.disko
            (./hosts + "/${hostName}/config.nix")
          ];
        }
      ) hosts;

      homeConfigurations = lib.mapAttrs' (
        hostName: system:
        lib.nameValuePair "${self.lib.username}@${hostName}" (
          inputs.home-manager.lib.homeManagerConfiguration {
            pkgs = pkgsFor.${system};
            extraSpecialArgs = {
              inherit
                inputs
                outputs
                rootPath
                hostName
                ;
            };
            modules = [ (./hosts + "/${hostName}/home.nix") ];
          }
        )
      ) hosts;

      checks = lib.mapAttrs (
        system: fmt:
        let
          names = builtins.attrNames (lib.filterAttrs (_: platform: platform == system) hosts);
        in
        {
          formatting = fmt.config.build.check self;
        }
        // lib.genAttrs names (name: self.nixosConfigurations.${name}.config.system.build.toplevel)
        // lib.listToAttrs (
          map (
            name:
            lib.nameValuePair "${name}-home"
              self.homeConfigurations."${self.lib.username}@${name}".activationPackage
          ) names
        )
      ) formatting;
    };
}
