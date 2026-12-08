# Custom packages, that can be defined similarly to ones from nixpkgs
# You can build them using 'nix build .#example'
pkgs: {
  # example = pkgs.callPackage ./example { };
  antigravity-acp = pkgs.callPackage ./antigravity-acp {
    inherit (pkgs.llm-agents) antigravity-cli;
  };
  dank-mono-nerdfont = pkgs.callPackage ./dank-mono-nerdfont { inherit pkgs; };
  jira-jr = pkgs.callPackage ./jira-jr { };
  ptot = pkgs.callPackage ./ptot { };
}
