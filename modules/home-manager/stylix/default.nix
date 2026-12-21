{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:
with lib;
let
  cfg = config.modules.stylix;
in
{
  imports = [
    inputs.stylix.homeModules.stylix
  ];

  options.modules.stylix = {
    enable = mkEnableOption "stylix";
  };

  config = mkMerge [
    # Stylix master lags home-manager master's release number; the mismatch is expected.
    { stylix.enableReleaseChecks = false; }
    (mkIf cfg.enable {
      stylix = import ../../shared/theme.nix { inherit pkgs; } // {
        targets.rofi.fonts.enable = false;
      };

      programs.rofi.settings.font =
        with config.stylix.fonts;
        "${monospace.name} ${toString sizes.popups}";

    })
  ];
}
