# ptot: the upstream tot CLI pointed at Pauls Job's own tot server (tot.paulsjob.ai).
# Guide: https://tot.paulsjob.ai/MU2c7Vj9z2dAohtpRRSveA
#
# Upstream installs this imperatively (`npm i -g @plannotator/tot` + curl the gist
# into ~/.local/bin). Here the CLI is built from its npm tarball and the wrapper's
# `npm root -g` lookup is bypassed via PTOT_CLI, so it survives nodejs bumps.
# The CLI's own state (~/.config/paul-tot/tot.json, the publish registry) is left
# to the script to create; don't manage it with home-manager.
{
  lib,
  buildNpmPackage,
  fetchurl,
  makeWrapper,
  stdenvNoCC,
  nodejs,
  curl,
  coreutils,
  gnugrep,
}:
let
  tot = buildNpmPackage rec {
    pname = "tot";
    version = "0.1.2";

    src = fetchurl {
      url = "https://registry.npmjs.org/@plannotator/tot/-/tot-${version}.tgz";
      hash = "sha256-HBmsRfbJg+6gO9pj4I+3ETf0Xhlj0zt7yN9OlnTgGAM=";
    };

    # The tarball ships no lockfile; this one covers runtime deps only, so
    # devDependencies are dropped from package.json to match it.
    postPatch = ''
      cp ${./package-lock.json} package-lock.json
      ${lib.getExe' nodejs "node"} -e '
        const fs = require("fs");
        const p = JSON.parse(fs.readFileSync("package.json"));
        delete p.devDependencies; delete p.scripts; delete p.packageManager;
        fs.writeFileSync("package.json", JSON.stringify(p, null, 2));
      '
    '';

    npmDepsHash = "sha256-bWK5nXblajfIRMHJyLXOsw+tgLCisJStS7SfHMcq+m0=";
    dontNpmBuild = true; # dist/ is prebuilt in the tarball
  };

  # Pinned gist revision, as the guide does.
  script = fetchurl {
    url = "https://gist.githubusercontent.com/sonhyrd/e065d05ca0cc2ec4ca09131074db77bc/raw/bcb5bda80197373c38642061729e6c311e431453/ptot";
    hash = "sha256-ngJufhmvuAUmDrbFgICoIPasJlrtAe7VAuSWcT3fQfI=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "ptot";
  inherit (tot) version;

  dontUnpack = true;
  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall
    install -Dm755 ${script} $out/libexec/ptot
    makeWrapper $out/libexec/ptot $out/bin/ptot \
      --set-default PTOT_CLI ${tot}/lib/node_modules/@plannotator/tot/dist/cli.js \
      --prefix PATH : ${
        lib.makeBinPath [
          nodejs
          curl
          coreutils
          gnugrep
        ]
      }
    runHook postInstall
  '';

  passthru = { inherit tot; };

  meta = {
    description = "tot CLI wrapper publishing to tot.paulsjob.ai";
    homepage = "https://tot.paulsjob.ai/MU2c7Vj9z2dAohtpRRSveA";
    license = lib.licenses.mit;
    mainProgram = "ptot";
  };
}
