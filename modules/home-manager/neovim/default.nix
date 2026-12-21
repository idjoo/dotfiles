{
  lib,
  config,
  inputs,
  ...
}:
let
  cfg = config.modules.neovim;
in
{
  imports = [
    inputs.nixvim.homeModules.nixvim

    ./autocommands.nix
    ./options.nix
    ./keymaps.nix
    ./plugins
  ];

  options.modules.neovim = {
    enable = lib.mkEnableOption "neovim";
  };

  config = lib.mkIf cfg.enable {
    programs.nixvim = {
      inherit (cfg) enable;
      defaultEditor = true;
      enableMan = true;

      nixpkgs.useGlobalPackages = true;
      # nixvim main tracks nixos-unstable, whose release number moves ahead
      # of nixvim's own until nixvim catches up.
      version.enableNixpkgsReleaseCheck = false;

      clipboard = {
        register = "unnamedplus";
        providers = {
          xsel.enable = true;
        };
      };

      globals.mapleader = " ";
    };
  };
}
