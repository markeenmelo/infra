{
  src,
  stdenvNoCC,
}:
stdenvNoCC.mkDerivation {
  pname = "noctalia-plugins";
  version = "0-unstable";
  inherit src;
  patches = [
    ../assets/noctalia-git-companion-ci.patch
    ../assets/noctalia-modernclock.patch
  ];
  postPatch = ''
    rm -r modernclock/fonts
    substituteInPlace tailscale/launcher.luau \
      --replace-fail 'function search(query)' 'function search(query) snapshot = noctalia.state.get(STATE_KEY) or snapshot'
    substituteInPlace pomodoro/plugin.toml --replace-fail 'dependencies = ["ffplay"]' 'dependencies = []'
    substituteInPlace zed-provider/plugin.toml --replace-fail '"zed", "nohup"' '"zeditor", "nohup"'
    substituteInPlace zed-provider/zed_provider.luau \
      --replace-fail 'sqlite3 -separator' 'sqlite3 -readonly -separator' \
      --replace-fail 'DISTINCT w.paths,' 'DISTINCT substr(w.paths, 1, instr(w.paths || char(10), char(10)) - 1),'
    substituteInPlace git_companion/plugin.toml --replace-fail '"gh", "glab", "gt", "xdg-open"' '"gt", "xdg-open"'
    substituteInPlace git_companion/service.luau \
      --replace-fail '"--assigned"' '"--assignee=@me"' \
      --replace-fail '"--authored"' '"--author=agents"'
    substituteInPlace git_companion/widget.luau \
      --replace-fail 'barWidget.setText(text)' 'barWidget.setText(text) barWidget.setVisible(text ~= "" or (noctalia.state.get("status") or "ok") ~= "ok" or (noctalia.state.get("error_detail") or "") ~= "")' \
      --replace-fail 'noctalia.state.watch("reviews_count", render)' 'noctalia.state.watch("reviews_count", render) noctalia.state.watch("status", render) noctalia.state.watch("error_detail", render)'
  '';
  installPhase = ''
    mkdir "$out"
    cp -r tailscale zed-provider nix-search git_companion podcasts pomodoro modernclock "$out/"
  '';
}
