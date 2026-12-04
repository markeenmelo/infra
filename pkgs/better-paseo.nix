{ buildNpmPackage, fetchFromGitHub }:
buildNpmPackage (finalAttrs: {
  pname = "better-paseo";
  version = "1.8.1";
  src = fetchFromGitHub {
    owner = "RoundRedDot";
    repo = "better-paseo";
    tag = finalAttrs.version;
    hash = "sha256-gdm2zxuUX0nPXE8NmNy+ZMLK1O/71kqmh9WmoaZQbrA=";
  };
  npmDepsHash = "sha256-K8eog+2E0z59acM+Na5w2YM+oVNgzBRbBeo1T71Hgks=";
  dontNpmBuild = true;
  installPhase = ''
    runHook preInstall
    npm prune --omit=dev --no-save
    cp -r . $out
    runHook postInstall
  '';
})
