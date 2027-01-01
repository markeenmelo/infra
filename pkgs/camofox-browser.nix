# shortcut: nixpkgs has no camofox-browser, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  camoufox,
  lib,
  buildNpmPackage,
  importNpmLock,
}:
let
  package = lib.importJSON "${src}/package.json";
  lock = lib.importJSON "${src}/package-lock.json";
  withoutDev = lib.flip removeAttrs [ "devDependencies" ];
in
buildNpmPackage {
  pname = "camofox-browser";
  inherit (package) version;
  inherit src;
  npmDeps = importNpmLock {
    # shortcut: npm rejects the lock under swagger-jsdoc's nested override, so it moves to the top level and nothing is pruned; drop both once upstream drops the override or npm accepts it
    package = lib.updateManyAttrsByPath [
      {
        path = [ "overrides" ];
        update =
          overrides:
          lib.mergeAttrsList [
            (removeAttrs overrides [ "swagger-jsdoc" ])
            overrides.swagger-jsdoc
          ];
      }
    ] (withoutDev package);
    packageLock = lib.mapAttrs (
      name: value:
      if name == "packages" then
        lib.mapAttrs (_: withoutDev) (lib.filterAttrs (_: entry: !(entry.dev or false)) value)
      else
        value
    ) lock;
  };
  inherit (importNpmLock) npmConfigHook;
  npmRebuildFlags = [ "--ignore-scripts" ];
  dontBuild = true;
  dontNpmPrune = true;
  npmPackFlags = [ "--ignore-scripts" ];
  makeWrapperArgs = [
    "--set CAMOUFOX_EXECUTABLE_PATH ${camoufox}/lib/camoufox/camoufox-bin"
    "--set CAMOFOX_CRASH_REPORT_ENABLED false"
  ];
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    pushd $out/lib/node_modules/@askjo/camofox-browser
    HOME=$TMPDIR node --input-type=module -e '
      import Database from "better-sqlite3";
      import { firefox } from "playwright-core";
      import { prepareExternalCamoufoxExecutable } from "./lib/camoufox-executable.js";
      new Database(":memory:").close();
      const { executablePath } = prepareExternalCamoufoxExecutable("${camoufox}/lib/camoufox/camoufox-bin");
      const browser = await firefox.launch({ executablePath });
      const page = await browser.newPage();
      await page.goto("data:text/html,<title>hermes</title>");
      if ((await page.title()) !== "hermes") throw new Error("Camoufox did not load the page");
      await browser.close();
    '
    popd
    runHook postInstallCheck
  '';
  meta.mainProgram = "camofox-browser";
}
