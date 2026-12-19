{
  pkgs,
  lib,
  config,
  ...
}:
with lib;
let
  cfg = config.modules.utils;
in
{
  options.modules.utils = {
    enable = mkEnableOption "utils";
    cli.enable = mkEnableOption "CLI utilities";
    nix.enable = mkEnableOption "Nix tooling utilities";
    gui.enable = mkEnableOption "GUI utilities";
  };

  config = mkIf cfg.enable {
    home.packages =
      with pkgs;
      [
        # archive
        unzip
        zip
        p7zip

        # core cli
        fd
        jq
        ripgrep
        openssl
        sqlite
        rclone
        git-filter-repo
        ffmpeg
      ]
      ++ optionals cfg.nix.enable [
        # nix tooling
        nix-init
        nix-output-monitor
        nurl
      ]
      ++ optionals cfg.cli.enable [
        # node
        bun
        pnpm
        ptot # publishes to tot.paulsjob.ai
        nodejs

        # python
        uv

        # git
        (symlinkJoin {
          name = "gh-with-t3-accounts";
          paths = [ gh ];
          postBuild = ''
            rm "$out/bin/gh"
            ln -s ${writeShellScript "gh" ''
              exec ${python3}/bin/python3 -I ${./gh-router.py} ${gh}/bin/gh ${git}/bin/git "$@"
            ''} "$out/bin/gh"
          '';
        })
        gitea-cli # gt, the official Gitea CLI

        # cloud/devops
        oci-cli
        cf
        docker-buildx

        wakatime-cli
        dust
      ]
      ++ optionals cfg.gui.enable [
        microsoft-edge
        google-chrome
        upscayl
        zapzap
        pear-desktop
        rusty-teams
      ];
  };
}
