# shortcut: nixpkgs has no Camoufox, so this repackages its release's binary; use nixpkgs' package and drop this file and the pin once it ships a build JobOps' Playwright can drive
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
    runHook postInstall
  '';
  meta = {
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
