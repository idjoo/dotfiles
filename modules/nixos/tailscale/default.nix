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

  # dragon's primary NIC sits behind OCI's NAT gateway, so peers behind home NAT could only
  # reach it via a DERP relay (too slow for video). A second VNIC (vnic-public, subnet
  # subnet-public 10.0.1.0/24, rt-public → igw-main, public IP 158.178.232.71, OCI list sl-tailscale
  # allows only UDP 41641) carries tailscaled's own traffic. Everything else keeps the NAT gateway.
  # Tailscale marks its underlay sockets 0x80000, so one policy rule routes just those.
  publicNic = {
    dev = "enp1s0";
    addr = "10.0.1.15";
    gateway = "10.0.1.1";
    table = "200";
  };
in
{
  options.modules.tailscale = {
    enable = mkEnableOption "tailscale";
  };
  config = mkIf cfg.enable (mkMerge [
    {
      services.tailscale = {
        enable = true;
        useRoutingFeatures = if isDragon then "server" else "client";
        extraSetFlags =
          [ "--accept-routes" ]
          ++ (if isDragon then [ "--advertise-exit-node" ] else [ "--exit-node=${dragonTailscaleIp}" ]);
      };
    }
    (mkIf isDragon {
      services.tailscale.openFirewall = true;

      systemd.services.tailscale-public-nic = with publicNic; {
        description = "Route tailscaled traffic out of the public-IP VNIC";
        wantedBy = [ "multi-user.target" ];
        before = [ "tailscaled.service" ];
        bindsTo = [ "sys-subsystem-net-devices-${dev}.device" ];
        after = [ "sys-subsystem-net-devices-${dev}.device" ];
        path = [
          pkgs.iproute2
          pkgs.procps
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ip link set ${dev} mtu 9000 up
          ip addr replace ${addr}/24 dev ${dev}
          ip route replace 10.0.1.0/24 dev ${dev} src ${addr} table ${table}
          ip route replace default via ${gateway} dev ${dev} src ${addr} table ${table}
          ip rule del priority 5200 2>/dev/null || true
          ip rule add priority 5200 fwmark 0x80000/0xff0000 lookup ${table}
          sysctl -qw net.ipv4.conf.${dev}.rp_filter=2
        '';
        preStop = ''
          ip rule del priority 5200 || true
          ip route flush table ${table} || true
        '';
      };
    })
  ]);
}
