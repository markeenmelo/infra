{ fetchgit, stdenvNoCC }:
let
  plugins = [
    "tailnet"
  ];
in
stdenvNoCC.mkDerivation {
  pname = "noctalia-plugins";
  version = "0-unstable-2026-11-29";
  src = fetchgit {
    url = "https://github.com/noctalia-dev/community-plugins";
    rev = "506ee45438a4169e7c8881fa61f93d7b7dcdd89d";
    hash = "sha256-AS5S68HDgLqO+9WNW0tKlBiq43hzcYYxeAlZBqIkq1U=";
    sparseCheckout = map (plugin: "/${plugin}") plugins;
  };
  postPatch = ''
    substituteInPlace tailnet/bar.luau \
      --replace-fail '["running"] = "primary"' '["running"] = "on_surface"'
  '';
  installPhase = ''
    mkdir "$out"
    cp -r ${toString plugins} "$out/"
  '';
}
