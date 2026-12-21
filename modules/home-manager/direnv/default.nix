{
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.direnv;
in
{
  options.modules.direnv = {
    enable = mkEnableOption "direnv";
  };
  config = mkIf cfg.enable {
    programs.direnv = {
      inherit (cfg) enable;

      nix-direnv.enable = cfg.enable;

      config = {
        global = {
          load_dotenv = true;
        };

        whitelist = {
          prefix = [
            "${config.home.homeDirectory}"
          ];
        };
      };
    };
  };
}
