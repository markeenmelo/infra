# shortcut: our own package, since nixpkgs' lacks the API tokens and gPodder sync oPodSync needs, Parakeet and yt-dlp; use pkgs.minuspod and drop this file and its pins once it has all four and is no older than the version running, whose database an older one may not open
{
  src,
  onnx-asr-src,
  lib,
  buildNpmPackage,
  chromaprint,
  ffmpeg-headless,
  makeWrapper,
  nodejs_26,
  python3,
  runCommand,
  yt-dlp,
}:
let
  ui = buildNpmPackage {
    name = "minuspod-ui";
    inherit src;
    sourceRoot = "source/frontend";
    nodejs = nodejs_26;
    npmDepsHash = "sha256-odI/SDpDn8OspeXfr1iHFeIqOfvkm2AY0X2/y6u4his=";
    env.CYPRESS_INSTALL_BINARY = "0";
    postUnpack = "chmod -R u+w source";
    installPhase = ''
      runHook preInstall
      cp -r ../static/ui $out
      runHook postInstall
    '';
  };
  python = python3.withPackages (ps: [
    ps.anthropic
    ps.beautifulsoup4
    ps.cryptography
    ps.defusedxml
    ps.feedparser
    ps.flask
    ps.flask-compress
    ps.flask-limiter
    ps.gunicorn
    ps.httpx
    ps.huggingface-hub
    ps.nh3
    ps.numpy
    # shortcut: MinusPod needs onnx-asr 0.13 and nixpkgs has 0.12; use ps.onnx-asr and drop the pin once nixpkgs has it
    (ps.onnx-asr.overridePythonAttrs { src = onnx-asr-src; })
    ps.openai
    ps.pillow
    ps.pyacoustid
    ps.pyjwt
    ps.pysocks
    ps.python-slugify
    ps.rapidfuzz
    ps.redis
    ps.requests
    ps.scikit-learn
    ps.scipy
    ps.tldextract
    ps.tzdata
    ps.websockets
  ]);
in
runCommand "minuspod"
  {
    nativeBuildInputs = [ makeWrapper ];
    passthru = { inherit ui; };
    meta.mainProgram = "minuspod";
  }
  ''
    root=$out/share/minuspod
    mkdir -p $root/static
    cp -r ${src}/{src,assets,version.py,openapi.yaml,gunicorn.conf.py,CHANGELOG.md} $root
    cp -r ${src}/assets $root/assets_builtin
    cp -r ${ui} $root/static/ui
    chmod -R u+w $root
    ${lib.getExe python} -m compileall -q --invalidation-mode unchecked-hash $root/src
    makeWrapper ${python}/bin/gunicorn $out/bin/minuspod \
      --chdir $root/src \
      --prefix PATH : ${
        lib.makeBinPath [
          chromaprint
          ffmpeg-headless
        ]
      } \
      --set MINUSPOD_YTDLP_PATH ${lib.getExe yt-dlp} \
      --add-flags "--config $root/gunicorn.conf.py main_app:app"
  ''
