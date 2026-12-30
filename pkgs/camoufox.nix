# shortcut: nixpkgs has no Camoufox, so this repackages its release's binary; use nixpkgs' package and drop this file and the pin once it ships a build the Playwright of JobOps and of camofox-browser can drive
{
  src,
  lib,
  stdenv,
  alsa-lib,
  autoPatchelfHook,
  curl,
  dbus-glib,
  gtk3,
  libGL,
  libpulseaudio,
  libva,
  libxtst,
  patchelfUnstable,
  pciutils,
  unzip,
}:
stdenv.mkDerivation {
  name = "camoufox";
  inherit src;
  nativeBuildInputs = [
    autoPatchelfHook
    patchelfUnstable
    unzip
  ];
  buildInputs = [
    alsa-lib
    dbus-glib
    gtk3
    libxtst
  ];
  runtimeDependencies = [
    curl
    libGL
    libpulseaudio
    libva.out
    pciutils
  ];
  patchelfFlags = [ "--no-clobber-old-sections" ];
  dontStrip = true;
  unpackPhase = ''
    runHook preUnpack
    mkdir -p $out/lib/camoufox
    unzip -q $src -d $out/lib/camoufox
    runHook postUnpack
  '';
  dontConfigure = true;
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    chmod -R u+w $out
    release=$(sed -n 's/^Version=//p' $out/lib/camoufox/application.ini)
    printf '{"version":"%s","build":"%s"}' "''${release%%-*}" "''${release#*-}" > $out/lib/camoufox/version.json
    runHook postInstall
  '';
  meta = {
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
