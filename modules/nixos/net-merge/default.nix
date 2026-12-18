{
  lib,
  config,
  inputs,
  ...
}:
with lib;
let
  cfg = config.modules.net-merge;
in
{
  imports = [
    inputs.net-merge.nixosModules.default
  ];

  options.modules.net-merge = {
    enable = mkEnableOption "net-merge (balance connections across Wi-Fi, Ethernet and phone tethers)";
    autostart = mkOption {
      type = types.bool;
      default = true;
      description = "Start the net-merge tray in every graphical session.";
    };
  };

  config = mkIf cfg.enable {
    # Installs a CAP_NET_ADMIN/CAP_NET_RAW wrapper at /run/wrappers/bin/net-merge
    # and trusts the net-merge TUN interface in the firewall.
    programs.net-merge = {
      enable = true;
      inherit (cfg) autostart;
    };
  };
}
