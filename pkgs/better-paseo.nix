{
  src,
  lib,
  buildNpmPackage,
  importNpmLock,
}:
buildNpmPackage {
  pname = "better-paseo";
  inherit ((lib.importJSON "${src}/package.json")) version;
  inherit src;
  npmDeps = importNpmLock { npmRoot = src; };
  inherit (importNpmLock) npmConfigHook;
  npmInstallFlags = [ "--omit=dev" ];
  buildPhase = ''
    runHook preBuild
    node scripts/build-client.mjs --install --force
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    test -f paseo-plugin.json
    cp -r . $out
    runHook postInstall
  '';
}
