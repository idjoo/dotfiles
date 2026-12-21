{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.bitwarden;
  bw = getExe pkgs.bitwarden-cli;
in
{
  options.modules.bitwarden = {
    enable = mkEnableOption "bitwarden";
    email = mkOption {
      type = types.str;
      default = "vian@idjo.cc";
      description = "The email address for your bitwarden account.";
    };
    serverUrl = mkOption {
      type = types.str;
      default = "https://vault.idjo.cc";
      description = "The Bitwarden/Vaultwarden server both rbw and bw talk to.";
    };
    pinentry = mkOption {
      type = types.package;
      default = if pkgs.stdenv.hostPlatform.isDarwin then pkgs.pinentry_mac else pkgs.pinentry-rofi;
      description = "The pinentry program rbw uses. Override on headless hosts.";
    };
    lockTimeout = mkOption {
      type = types.ints.positive;
      default = 8 * 60 * 60;
      description = "Seconds rbw-agent keeps the vault unlocked before asking for the master password again.";
    };
  };
  config = mkIf cfg.enable {
    home.packages = [ pkgs.bitwarden-cli ];

    programs.rbw = {
      inherit (cfg) enable;
      settings = {
        inherit (cfg) email;
        base_url = cfg.serverUrl;
        lock_timeout = cfg.lockTimeout;
        inherit (cfg) pinentry;
      };
    };

    # bw keeps its server in a mutable data.json, so point it at ours on
    # activation. It refuses to change server while logged in, hence the warning.
    home.activation.bitwardenCliServer = hm.dag.entryAfter [ "writeBoundary" ] ''
      current="$(${bw} config server 2>/dev/null || true)"
      if [ "''${current%/}" != "${removeSuffix "/" cfg.serverUrl}" ]; then
        run ${bw} config server ${escapeShellArg cfg.serverUrl} \
          || warnEcho "bw: could not set server to ${cfg.serverUrl}; run 'bw logout' and switch again"
      fi
    '';
  };
}
