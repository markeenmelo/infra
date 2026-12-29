# shortcut: nixpkgs has no Helium browser, so this wraps its release's AppImage; use nixpkgs' package and drop this file and the pin once it ships one
{
  src,
  version,
  appimageTools,
}:
let
  pname = "helium";
  contents = appimageTools.extract { inherit pname version src; };
in
appimageTools.wrapType2 {
  inherit pname version src;
  extraBwrapArgs = [ "--ro-bind-try /etc/chromium /etc/chromium" ];
  extraInstallCommands = ''
    install -Dm444 ${contents}/helium.desktop -t $out/share/applications
    cp -r ${contents}/usr/share/icons $out/share
  '';
  meta = {
    mainProgram = "helium";
    platforms = [ "x86_64-linux" ];
  };
}
