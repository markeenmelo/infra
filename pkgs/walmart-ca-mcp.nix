{
  src,
  lib,
  buildNpmPackage,
  chromium,
  importNpmLock,
  writeShellApplication,
  xvfb-run,
}:
let
  server = buildNpmPackage {
    pname = "walmart-ca-mcp";
    inherit ((lib.importJSON "${src}/package.json")) version;
    inherit src;
    postPatch = ''
      substituteInPlace src/browser.ts --replace-fail "'--no-sandbox'" \
        "'--disk-cache-dir=/tmp/walmart-cache', '--disk-cache-size=268435456'"
    '';
    npmDeps = importNpmLock { npmRoot = src; };
    inherit (importNpmLock) npmConfigHook;
    npmRebuildFlags = [ "--ignore-scripts" ];
    makeWrapperArgs = [ "--set CHROME_PATH ${lib.getExe chromium}" ];
    meta.mainProgram = "walmart-ca-mcp";
  };
in
writeShellApplication {
  name = "walmart-ca-mcp";
  runtimeInputs = [ xvfb-run ];
  text = ''
    exec xvfb-run -a -s "-screen 0 1366x900x24 -nolisten tcp" ${lib.getExe server}
  '';
}
