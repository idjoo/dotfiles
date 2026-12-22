{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.bitwarden;
in
{
  options.modules.bitwarden = {
    enable = mkEnableOption "bitwarden";
    email = mkOption {
      type = types.str;
      default = "vian@idjo.cc";
      description = "The email address for your Bitwarden account.";
    };
    serverUrl = mkOption {
      type = types.str;
      default = "https://vault.idjo.cc";
      description = "The server URL for rbw.";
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
    # rbw starts rbw-agent on demand. Keep SSH under Keychain.
    programs.rbw = {
      inherit (cfg) enable;
      settings = {
        inherit (cfg) email;
        base_url = cfg.serverUrl;
        lock_timeout = cfg.lockTimeout;
        inherit (cfg) pinentry;
      };
    };
  };
}
