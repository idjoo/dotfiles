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
    relayServerPort = mkOption {
      type = types.nullOr types.port;
      default = null;
      description = ''
        Run a Tailscale peer relay on this UDP port and open it in the firewall.
        Peers behind hard NAT (dragon) then relay through this node instead of DERP.
        Needs a tailscale.com/cap/relay grant in the tailnet policy.
      '';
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
      ++ optional cfg.useExitNode "--exit-node=${dragonTailscaleIp}"
      ++ optional (cfg.relayServerPort != null) "--relay-server-port=${toString cfg.relayServerPort}";
    };
    # Stay "active" after running, so a switch restarts it when the set flags change
    # (switch-to-configuration skips oneshots that have already exited).
    systemd.services.tailscaled-set.serviceConfig.RemainAfterExit = true;
    networking.firewall.allowedUDPPorts = optional (cfg.relayServerPort != null) cfg.relayServerPort;
  };
}
