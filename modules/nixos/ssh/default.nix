{
  pkgs,
  lib,
  config,
  outputs,
  rootPath,
  ...
}:
with lib;
let
  cfg = config.modules.ssh;
  keys = import (rootPath + /keys.nix);

  rofi-askpass = pkgs.writers.writeBashBin "rofi-askpass" ''
    ${pkgs.rofi}/bin/rofi -dmenu -password -i -no-fixed-num-lines -p "password: "
  '';
in
{
  options.modules.ssh = {
    enable = mkEnableOption "ssh";
    askPassword = mkOption {
      type = types.bool;
      default = true;
      description = "Use rofi as the SSH askpass (graphical hosts).";
    };
  };
  config = mkIf cfg.enable {
    services.openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = false;
        KbdInteractiveAuthentication = false;
        PermitRootLogin = "prohibit-password";
      };
    };

    # Every one of my devices' personal keys (keys.nix) can log in to every machine.
    users.users.${outputs.lib.username}.openssh.authorizedKeys.keys = keys.authorizedKeys;

    programs.ssh = mkIf cfg.askPassword {
      askPassword = "${rofi-askpass}/bin/rofi-askpass";
    };
  };
}
