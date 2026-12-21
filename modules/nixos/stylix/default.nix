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
    inputs.stylix.nixosModules.stylix
  ];

  options.modules.stylix = {
    enable = mkEnableOption "stylix";
  };

  config = mkMerge [
    # Stylix master lags nixos-unstable's release number; the mismatch is expected.
    { stylix.enableReleaseChecks = false; }
    (mkIf cfg.enable {
      stylix = import ../../shared/theme.nix { inherit pkgs; };
    })
  ];
}
