{
  lib,
  stdenvNoCC,
  src,
}:
stdenvNoCC.mkDerivation {
  pname = "open-code-review";
  inherit ((lib.importJSON ../.tack/pins.lock.json).open-code-review) version;
  inherit src;
  dontUnpack = true;
  dontStrip = true;
  installPhase = ''
    install -Dm755 "$src" "$out/bin/ocr"
  '';
  meta = {
    mainProgram = "ocr";
    platforms = [ "x86_64-linux" ];
  };
}
