# shortcut: nixpkgs has no Easynews indexer, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  python3,
  writeShellApplication,
}:
let
  python = python3.withPackages (ps: [
    ps.flask
    ps.gunicorn
    ps.requests
  ]);
in
writeShellApplication {
  name = "easynews-indexer";
  text = ''exec ${python}/bin/gunicorn --chdir ${src} --no-control-socket "$@" server:APP'';
}
