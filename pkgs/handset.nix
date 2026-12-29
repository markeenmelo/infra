# shortcut: nixpkgs has no Handset, so this builds it from its pin; use nixpkgs' package and drop this file and the pin once it ships one
{
  lib,
  src,
  python3Packages,
  kdePackages,
  qt6,
  dbus,
}:
python3Packages.buildPythonApplication {
  pname = "handset";
  inherit ((lib.importJSON ../.tack/pins.lock.json).handset) version;
  pyproject = true;
  inherit src;
  build-system = [ python3Packages.setuptools ];
  nativeBuildInputs = [ qt6.wrapQtAppsHook ];
  buildInputs = [
    kdePackages.kirigami
    kdePackages.qqc2-desktop-style
    qt6.qtsvg
    qt6.qtwayland
  ];
  dependencies = with python3Packages; [
    jeepney
    pyside6
  ];
  dontWrapQtApps = true;
  preFixup = ''makeWrapperArgs+=("''${qtWrapperArgs[@]}")'';
  postInstall = ''
    install -Dm444 data/io.github.kennyporto.Handset.desktop -t "$out/share/applications"
    install -Dm444 data/io.github.kennyporto.Handset.svg -t "$out/share/icons/hicolor/scalable/apps"
  '';
  nativeCheckInputs = [
    dbus
    python3Packages.pytestCheckHook
  ];
  preCheck = ''
    export HOME=$TMPDIR QT_QPA_PLATFORM=offscreen
  '';
  postCheck = ''
    status=0
    timeout 20 dbus-run-session --config-file=${dbus}/share/dbus-1/session.conf -- "$out/bin/handset" --hidden || status=$?
    if [ "$status" -ne 124 ]; then
      echo "handset exited with $status instead of staying up with its window loaded" >&2
      exit 1
    fi
  '';
  meta.mainProgram = "handset";
}
