# shortcut: nixpkgs has neither Blackboard Sync nor its libraries, so this builds it from the blackboard-sync group's pins; use nixpkgs' package and drop this file and the pins once it ships them
{
  lib,
  inputs,
  python3Packages,
  qt6,
  copyDesktopItems,
  makeDesktopItem,
  writableTmpDirAsHomeHook,
}:
let
  pins = lib.importJSON ../.tack/pins.lock.json;
  library =
    pname: importName: dependencies:
    python3Packages.buildPythonPackage {
      inherit pname dependencies;
      inherit (pins.${pname}) version;
      pyproject = true;
      src = inputs.${pname};
      env.SETUPTOOLS_SCM_PRETEND_VERSION = pins.${pname}.version;
      build-system = with python3Packages; [
        setuptools
        setuptools-scm
      ];
      pythonImportsCheck = [ importName ];
    };
  tiny-api-client = library "tiny-api-client" "tiny_api_client" (
    with python3Packages;
    [
      requests
      typing-extensions
    ]
  );
  bblearn = library "bblearn" "blackboard" (
    [ tiny-api-client ]
    ++ (with python3Packages; [
      pathvalidate
      pydantic
      requests
      typing-extensions
      tzdata
    ])
  );
  bwfilters = library "bwfilters" "bwfilters" [ python3Packages.typing-extensions ];
  whoisit = library "whoisit" "whoisit" (
    with python3Packages;
    [
      httpx
      python-dateutil
      requests
      typing-extensions
      urllib3
    ]
  );
in
python3Packages.buildPythonApplication {
  pname = "blackboardsync";
  inherit (pins.blackboardsync) version;
  pyproject = true;
  src = inputs.blackboardsync;
  env.SETUPTOOLS_SCM_PRETEND_VERSION = pins.blackboardsync.version;
  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];
  nativeBuildInputs = [
    copyDesktopItems
    qt6.wrapQtAppsHook
  ];
  buildInputs = [
    qt6.qtsvg
    qt6.qtwayland
  ];
  dependencies = [
    bblearn
    bwfilters
    whoisit
  ]
  ++ (with python3Packages; [
    appdirs
    beautifulsoup4
    packaging
    pathvalidate
    pydantic
    pyqt6
    pyqt6-webengine
    requests
  ]);
  dontWrapQtApps = true;
  preFixup = ''makeWrapperArgs+=("''${qtWrapperArgs[@]}")'';
  # shortcut: without git's file list setuptools installs the modules alone, so the data files are copied here; drop once upstream declares its package data
  postInstall = ''
    cp -r --no-preserve=mode blackboard_sync/. $out/${python3Packages.python.sitePackages}/blackboard_sync
    install -D -m 0644 blackboard_sync/assets/logo.png $out/share/icons/hicolor/512x512/apps/blackboard-sync.png
  '';
  desktopItems = [
    (makeDesktopItem {
      name = "blackboard-sync";
      desktopName = "Blackboard Sync";
      exec = "blackboardsync";
      icon = "blackboard-sync";
      categories = [ "Education" ];
    })
  ];
  nativeCheckInputs =
    (with python3Packages; [
      hypothesis
      pytest-mock
      pytest-qt
      pytestCheckHook
    ])
    ++ [ writableTmpDirAsHomeHook ];
  preCheck = "export QT_QPA_PLATFORM=offscreen";
  pythonImportsCheck = [ "blackboard_sync" ];
  meta.mainProgram = "blackboardsync";
}
