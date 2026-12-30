# shortcut: nixpkgs has no ShellTint helper, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  version,
  sites,
  lib,
  stdenvNoCC,
  importNpmLock,
  makeWrapper,
  nodejs,
  python3,
  bash,
  bubblewrap,
  coreutils,
  curl,
  diffutils,
  gnugrep,
  util-linux,
  writeShellScriptBin,
}:
let
  sandboxedNode = writeShellScriptBin "node" ''
    cache="''${SHELLTINT_CACHE:-''${XDG_CACHE_HOME:-$HOME/.cache}/shelltint}"
    ${lib.getExe' coreutils "mkdir"} -p "$cache/userstyles"
    exec ${lib.getExe bubblewrap} --unshare-all --die-with-parent --new-session --clearenv \
      --setenv SHELLTINT_CACHE "$cache" --setenv HOME / \
      --ro-bind ${builtins.storeDir} ${builtins.storeDir} --proc /proc --dev /dev --tmpfs /tmp \
      --ro-bind "$cache" "$cache" --bind "$cache/userstyles" "$cache/userstyles" --chdir / \
      ${lib.getExe nodejs} "$@"
  '';
  hosts = builtins.toFile "shelltint-hosts.mjs" "export default ${builtins.toJSON sites};\n";
in
stdenvNoCC.mkDerivation {
  pname = "shelltint";
  inherit src version;
  nativeBuildInputs = [ makeWrapper ];
  postPatch = ''
    substituteInPlace builder/local-styles.mjs \
      --replace-fail 'const HEX' 'import { siteStyles } from "./site-styles.mjs";
    const HEX' \
      --replace-fail 'return [{' 'return [...siteStyles(roleColours(palette?.roles)), {'
    substituteInPlace builder/build.mjs \
      --replace-fail "if (!entry || typeof entry.sourceCode !== 'string') continue;" "if (!entry || typeof entry.sourceCode !== 'string') continue;
        entry.sourceCode = entry.sourceCode.replace('domain(\"yewtu.be\")', (known) => known + ', domain(\"' + hosts.invidious + '\")');" \
      --replace-fail "import fs from 'node:fs';" "import fs from 'node:fs';
    import hosts from './hosts.mjs';"
    substituteInPlace host/shelltint/host.py \
      --replace-fail 'self.palette = palette.load()' 'self.palette = None'
    cp ${../assets/shelltint-sites.mjs} builder/site-styles.mjs
    cp ${hosts} builder/hosts.mjs
    cp docs/styles/homepage.css builder/homepage.css
    ln -s ${
      importNpmLock.buildNodeModules {
        npmRoot = "${src}/builder";
        inherit nodejs;
      }
    }/node_modules builder/node_modules
  '';
  doCheck = true;
  nativeCheckInputs = [
    nodejs
    python3
  ];
  checkPhase = ''
    runHook preCheck
    (cd host && python3 -m unittest discover -s tests)
    node --input-type=module -e '
      import { buildLocalStyles } from "./builder/local-styles.mjs";
      const styles = buildLocalStyles({ roles: { primary: "#112233", surface: "#000000", on_surface: "#ffffff" } });
      const bad = styles.filter(({ blocks: [{ css, matchers }] }) => !/#112233|17, 34, 51/.test(css) || /undefined/.test(css + JSON.stringify(matchers)));
      if (styles.length !== 20 || bad.length) throw new Error(JSON.stringify(bad));
    '
    export SHELLTINT_CACHE="$TMPDIR/cache"
    mkdir -p "$SHELLTINT_CACHE"
    echo untouched > "$SHELLTINT_CACHE/state.json"
    ${lib.getExe sandboxedNode} -e '
      const fs = require("node:fs");
      fs.writeFileSync(process.env.SHELLTINT_CACHE + "/userstyles/ok", "");
      for (const escape of [
        () => fs.writeFileSync(process.env.SHELLTINT_CACHE + "/state.json", "changed"),
        () => fs.readdirSync(process.argv[1]),
      ]) {
        try { escape(); } catch { continue; }
        throw new Error("the sandbox let through " + escape);
      }
    ' "$PWD"
    test -e "$SHELLTINT_CACHE/userstyles/ok"
    runHook postCheck
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/shelltint" "$out/lib/mozilla/native-messaging-hosts"
    cp -r host builder "$out/share/shelltint/"
    makeWrapper ${lib.getExe python3} "$out/bin/shelltint-host" \
      --add-flags "$out/share/shelltint/host/shelltint_host.py" \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --prefix PATH : ${
        lib.makeBinPath [
          bash
          coreutils
          curl
          diffutils
          gnugrep
          sandboxedNode
          python3
          util-linux
        ]
      }
    printf '%s' ${
      lib.escapeShellArg (
        builtins.toJSON {
          name = "shelltint";
          description = "ShellTint helper";
          path = "@out@/bin/shelltint-host";
          type = "stdio";
          allowed_extensions = [ "shelltint@jazzmedo" ];
        }
      )
    } > "$out/lib/mozilla/native-messaging-hosts/shelltint.json"
    substituteInPlace "$out/lib/mozilla/native-messaging-hosts/shelltint.json" --subst-var out
    runHook postInstall
  '';
}
