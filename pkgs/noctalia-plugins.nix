{
  src,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  pname = "noctalia-plugins";
  version = "0-unstable";
  inherit src;
  postPatch = ''
    substituteInPlace tailnet/bar.luau \
      --replace-fail '["running"] = "primary"' '["running"] = "on_surface"'
    substituteInPlace zed-provider/plugin.toml --replace-fail '"zed", "nohup"' '"zeditor", "nohup"'
    substituteInPlace zed-provider/zed_provider.luau \
      --replace-fail 'sqlite3 -separator' 'sqlite3 -readonly -separator' \
      --replace-fail 'DISTINCT w.paths,' 'DISTINCT substr(w.paths, 1, instr(w.paths || char(10), char(10)) - 1),'
  '';
  installPhase = ''
    mkdir "$out"
    cp -r tailnet zed-provider nix-search "$out/"
  '';
}
