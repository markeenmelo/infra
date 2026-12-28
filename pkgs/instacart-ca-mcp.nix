{
  src,
  lib,
  buildNpmPackage,
  chromium,
  importNpmLock,
}:
buildNpmPackage {
  pname = "instacart-ca-mcp";
  inherit ((lib.importJSON "${src}/package.json")) version;
  inherit src;
  patches = [ ./instacart-ca-mcp.patch ];
  npmDeps = importNpmLock { npmRoot = src; };
  inherit (importNpmLock) npmConfigHook;
  npmRebuildFlags = [ "--ignore-scripts" ];
  makeWrapperArgs = [ "--set CHROME_PATH ${lib.getExe chromium}" ];
  meta.mainProgram = "instacart-ca-mcp";
}
