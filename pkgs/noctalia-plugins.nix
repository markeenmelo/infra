{
  src,
  lib,
  stdenvNoCC,
  bash,
  coreutils,
  curl,
  findutils,
  gawk,
  gnugrep,
  gnused,
  jq,
}:
let
  plugins = [
    "tailnet"
    "claudecode"
  ];
in
stdenvNoCC.mkDerivation {
  pname = "noctalia-plugins";
  version = "0-unstable";
  inherit src;
  postPatch = ''
    substituteInPlace tailnet/bar.luau \
      --replace-fail '["running"] = "primary"' '["running"] = "on_surface"'
    substituteInPlace claudecode/service.luau \
      --replace-fail 'noctalia.commandExists("jq") and noctalia.commandExists("curl")' 'true'
    substituteInPlace claudecode/get-claude-usage \
      --replace-fail 'if [ -z "$refresh_token" ]; then' 'if true; then' \
      --replace-fail 'claude --version 2>/dev/null' 'true' \
      --replace-fail 'PRICING_CACHE="''${CLAUDE_DIR}/pricing-cache.json"' 'STATE_DIR="''${XDG_CACHE_HOME:-''${HOME}/.cache}/noctalia-claudecode"
    mkdir -p "$STATE_DIR"
    PRICING_CACHE="$STATE_DIR/pricing-cache.json"' \
      --replace-fail 'USAGE_CACHE="''${CLAUDE_DIR}/usage-cache.json"' 'USAGE_CACHE="$STATE_DIR/usage-cache.json"' \
      --replace-fail 'prof_cache="''${CLAUDE_DIR}/usage-cache-''${pname}.json"' 'prof_cache="$STATE_DIR/usage-cache-''${pname}.json"' \
      --replace-fail 'set -eu' 'set -eu
    export PATH=${
      lib.makeBinPath [
        bash
        coreutils
        curl
        findutils
        gawk
        gnugrep
        gnused
        jq
      ]
    }:$PATH'
  '';
  installPhase = ''
    mkdir "$out"
    cp -r ${toString plugins} "$out/"
  '';
}
