{
  lib,
  texliveBasic,
  writeShellApplication,
}:
let
  tex = texliveBasic.withPackages (ps: [
    ps.babel-english
    ps.enumitem
    ps.fancyhdr
    ps.fontawesome5
    ps.marvosym
    ps.preprint
    ps.titlesec
    ps.ulem
    ps.xetex
  ]);
in
writeShellApplication {
  name = "jobops-latex";
  text = ''
    if [ "$#" -ne 3 ] || [ "$1" != --outdir ]; then
      echo "usage: jobops-latex --outdir DIR FILE" >&2
      exit 2
    fi
    for _ in 1 2; do
      ${lib.getExe' tex "xelatex"} -no-shell-escape -interaction=nonstopmode -halt-on-error \
        -output-directory="$2" "$3" > "$2/output" || {
        tail -n 15 "$2/output" >&2
        exit 1
      }
    done
  '';
}
