{
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.k9s;
in
{
  options.modules.k9s = {
    enable = mkEnableOption "k9s";
  };
  config = mkIf cfg.enable {
    # Colours come from stylix's k9s target, which writes the "stylix" skin and
    # selects it. Motion is vim-style out of the box (j/k, h/l, g/G, ctrl-f/b,
    # / to filter, : for commands); `e` edits in $EDITOR.
    programs.k9s = {
      inherit (cfg) enable;

      # Forced: stylix sets a top-level `ui.skin`, which k9s's config schema
      # rejects. home-manager already selects the stylix skin as k9s.ui.skin.
      settings = mkForce {
        # nix pins the version, so the in-app upgrade nag is just noise
        k9s.skipLatestRevCheck = true;
      };

      aliases = {
        dp = "deployments";
        sec = "v1/secrets";
        jo = "jobs";
        cr = "clusterroles";
        crb = "clusterrolebindings";
        ro = "roles";
        rb = "rolebindings";
        np = "networkpolicies";
      };
    };
  };
}
