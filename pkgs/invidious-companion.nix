# shortcut: nixpkgs has no Invidious companion, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  deno,
  lib,
  stdenvNoCC,
}:
let
  entrypoint = "src/main.ts";
  included = [
    "src/lib/helpers/getFetchClient.ts"
    "src/lib/helpers/youtubePlayerReq.ts"
  ];
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "invidious-companion";
  version = "0-unstable";
  inherit src;

  npmDeps = stdenvNoCC.mkDerivation {
    name = "invidious-companion-deps";
    inherit src;
    nativeBuildInputs = [ deno ];
    dontConfigure = true;
    dontFixup = true;
    buildPhase = ''
      export DENO_DIR=$TMPDIR/deno
      deno install --frozen --vendor --node-modules-dir=auto --entrypoint ${
        toString ([ entrypoint ] ++ included)
      }
    '';
    installPhase = ''
      mkdir "$out"
      cp -r vendor node_modules "$out"
    '';
    outputHashMode = "recursive";
    outputHash = "sha256-/raDKFkvhF94eYU8m/2JB/SBNb/tBCEADsuOpUNCxZQ=";
  };

  nativeBuildInputs = [ deno ];
  dontConfigure = true;
  buildPhase = ''
    export DENO_DIR=$TMPDIR/deno DENORT_BIN=${lib.getExe' deno.denort "denort"}
    cp -r ${finalAttrs.npmDeps}/. .
    chmod -R u+w vendor node_modules
    deno compile --cached-only --frozen --vendor --node-modules-dir=auto \
      ${lib.concatMapStringsSep " " (file: "--include ${file}") included} \
      --allow-net --allow-env --allow-read --allow-sys=hostname \
      --allow-write=/var/tmp/youtubei.js \
      --output invidious-companion ${entrypoint}
  '';
  installPhase = ''
    install -D invidious-companion "$out/bin/invidious-companion"
  '';
  dontFixup = true;

  meta = {
    description = "Companion that retrieves YouTube's video streams for Invidious";
    homepage = "https://github.com/iv-org/invidious-companion";
    license = lib.licenses.agpl3Only;
    mainProgram = "invidious-companion";
  };
})
