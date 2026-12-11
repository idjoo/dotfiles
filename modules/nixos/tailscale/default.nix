{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.tailscale;
  isDragon = config.networking.hostName == "dragon";
  # dragon's Tailscale IP. `tailscale set --exit-node` can't resolve hostnames while
  # tailscaled is still starting up (e.g. right after a restart during switch).
  dragonTailscaleIp = "100.66.23.1";
in
{
  options.modules.tailscale = {
    enable = mkEnableOption "tailscale";
    useExitNode = mkOption {
      type = types.bool;
      default = !isDragon;
      description = "Send all traffic through dragon's exit node (personal devices). Off for servers.";
    };
  };
  config = mkIf cfg.enable {
    services.tailscale = {
      enable = true;
      useRoutingFeatures = if isDragon then "server" else "client";
      extraSetFlags = [
        "--accept-routes"
      ]
      ++ optional isDragon "--advertise-exit-node"
      ++ optional cfg.useExitNode "--exit-node=${dragonTailscaleIp}";
    };
  };
}
