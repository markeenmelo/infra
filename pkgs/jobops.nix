# shortcut: nixpkgs has no JobOps, so this builds it from its pin; use nixpkgs' package, overridden with the substitutions below still needed, once it ships one, and drop the pin once homepage.nix takes its icon from there
{
  src,
  buildNpmPackage,
  callPackage,
  camoufox,
  fetchNpmDeps,
  lib,
  nodejs_22,
  npm-lockfile-fix,
  python3,
}:
let
  latex = callPackage ./jobops-latex.nix { };
  # shortcut: upstream's lockfile lacks the URL and hash of about a hundred packages, so the fetch fills them in; drop this and postPatch's cp once it is complete
  npmDeps = fetchNpmDeps {
    name = "jobops-npm-deps";
    inherit src;
    hash = "sha256-9+dSkOcZ/L2L7OT8l4E/oPeCp3ExfncPKX6wPoHoldA=";
    fetcherVersion = 2;
    nativeBuildInputs = [
      (npm-lockfile-fix.overridePythonAttrs { dontCheckPythonMetadata = true; })
    ];
    postPatch = "npm-lockfile-fix package-lock.json";
  };
in
buildNpmPackage {
  name = "jobops";
  inherit src npmDeps;
  passthru = { inherit latex; };
  nodejs = nodejs_22;
  npmDepsFetcherVersion = 2;
  # shortcut: upstream caps a Claude answer at 4096 tokens, which its thinking counts against, so a long résumé would be cut off; drop the substitution once upstream raises it
  # shortcut: upstream gives a board 10 minutes and drops all it found when they run out, while LinkedIn takes over a minute a term; drop the discover-jobs.ts substitutions once upstream keeps partial results or makes the limit a setting
  # shortcut: upstream has no setting to turn passwords off, so the SignInPage.tsx substitutions hide the form and keep its error line; drop them once it has one
  postPatch = ''
    cp ${npmDeps}/package-lock.json package-lock.json
    substituteInPlace orchestrator/src/server/services/llm/providers/anthropic.ts \
      --replace-fail 'DEFAULT_MAX_TOKENS = 4096' 'DEFAULT_MAX_TOKENS = 16000'
    substituteInPlace orchestrator/src/server/pipeline/steps/discover-jobs.ts \
      --replace-fail 'DISCOVERY_SOURCE_TIMEOUT_MS = 10 *' 'DISCOVERY_SOURCE_TIMEOUT_MS = 30 *' \
      --replace-fail 'timed out after 10 minutes' 'timed out after 30 minutes'
    substituteInPlace orchestrator/src/client/pages/SignInPage.tsx \
      --replace-fail '<form className="space-y-4"' '<form className="space-y-4 [&>:not([role=alert])]:hidden"' \
      --replace-fail 'Enter your JobOps username and password.' 'Use your Authelia account.'
  '';
  nativeBuildInputs = [ python3 ];
  npmFlags = [
    "--ignore-scripts"
    "--legacy-peer-deps"
  ];
  buildPhase = ''
    runHook preBuild
    npm rebuild better-sqlite3 --build-from-source
    npm --workspace orchestrator run build:client
    npm --workspace docs-site run build
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    mv docs-site/build orchestrator/dist/docs
    npm prune --omit=dev --no-audit --no-fund --offline
    root=$out/share/jobops
    mkdir -p $root/docs-site
    cp -r node_modules package.json orchestrator extractors career-boards shared visa-sponsor-providers $root
    cp docs-site/package.json $root/docs-site
    for extractor in adzuna gradcracker jobspy; do
      mkdir $root/extractors/$extractor/storage
    done
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    pushd $out/share/jobops/extractors/browser-utils
    HOME=$TMPDIR node --input-type=module -e '
      import { firefox } from "playwright";
      const browser = await firefox.launch({ executablePath: "${camoufox}/lib/camoufox/camoufox-bin" });
      const page = await browser.newPage();
      await page.goto("data:text/html,<title>jobops</title>");
      if ((await page.title()) !== "jobops") throw new Error("Camoufox did not load the page");
      await browser.close();
    '
    popd
    TECTONIC_BIN=${lib.getExe latex} node $out/share/jobops/node_modules/tsx/dist/cli.mjs \
      --tsconfig $out/share/jobops/orchestrator/tsconfig.json ${../assets/jobops-latex-check.mts} $out/share/jobops $TMPDIR
    runHook postInstallCheck
  '';
}
