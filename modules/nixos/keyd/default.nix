{
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.keyd;
in
{
  options.modules.keyd = {
    enable = mkEnableOption "keyd key remapping daemon";
  };

  config = mkIf cfg.enable {
    services.keyd = {
      enable = true;
      keyboards.default = {
        ids = [ "*" ];
        settings = {
          main = {
            # Tap: Esc. Hold: activate the caps layer.
            capslock = "overload(caps, esc)";
          };

          # Vim-style arrows while CapsLock is held.
          caps = {
            h = "left";
            j = "down";
            k = "up";
            l = "right";
            p = "C-S-v";
          };
        };
      };
    };
  };
}
