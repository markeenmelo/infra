# shortcut: nixpkgs has no Mealie MCP server, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  lib,
  buildNpmPackage,
  importNpmLock,
}:
buildNpmPackage {
  pname = "mealie-mcp";
  inherit ((lib.importJSON "${src}/package.json")) version;
  inherit src;
  npmDeps = importNpmLock { npmRoot = src; };
  inherit (importNpmLock) npmConfigHook;
  npmRebuildFlags = [ "--ignore-scripts" ];
  meta.mainProgram = "mealie-mcp";
}
