# shortcut: nixpkgs has neither Linux Voice Assistant nor the two pymicro libraries, so this builds it from the home-assistant group's pins; use nixpkgs' package and drop this file and the pins once it ships them
{
  lib,
  python3Packages,
  autoPatchelfHook,
  inputs,
}:
let
  pins = lib.importJSON ../.tack/pins.lock.json;
  pymicro-features = python3Packages.buildPythonPackage {
    pname = "pymicro-features";
    version = pins.pymicro-features.version;
    pyproject = true;
    src = inputs.pymicro-features;
    build-system = [ python3Packages.setuptools ];
    pythonImportsCheck = [ "pymicro_features" ];
  };
  pymicro-wakeword = python3Packages.buildPythonPackage {
    pname = "pymicro-wakeword";
    version = pins.pymicro-wakeword.version;
    pyproject = true;
    src = inputs.pymicro-wakeword;
    postPatch = "python ./script/copy_lib";
    nativeBuildInputs = [ autoPatchelfHook ];
    build-system = [ python3Packages.setuptools ];
    dependencies = [
      python3Packages.numpy
      pymicro-features
    ];
    pythonImportsCheck = [ "pymicro_wakeword" ];
  };
in
python3Packages.buildPythonApplication {
  pname = "linux-voice-assistant";
  version = pins.linux-voice-assistant.version;
  pyproject = true;
  src = inputs.linux-voice-assistant;
  env.SETUPTOOLS_SCM_PRETEND_VERSION = pins.linux-voice-assistant.version;
  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];
  pythonRelaxDeps = true;
  pythonRemoveDeps = [ "python-mpv" ];
  dependencies = [
    pymicro-wakeword
  ]
  ++ (with python3Packages; [
    aioesphomeapi
    getmac
    mpv
    netifaces2
    numpy
    pulsectl-asyncio
    pyopen-wakeword
    soundcard
    types-protobuf
    # shortcut: webrtc-noise-gain 1.3.0 subclasses the compiler of setuptools' private distutils, which setuptools 84 no longer takes; drop once nixpkgs' webrtc-noise-gain builds
    (webrtc-noise-gain.overridePythonAttrs (old: {
      postPatch = old.postPatch + ''
        substituteInPlace setup.py --replace-fail "from setuptools._distutils.unixccompiler" "from distutils.unixccompiler"
      '';
    }))
    websockets
    zeroconf
  ]);
  postInstall = "cp -r sounds wakewords $out/${python3Packages.python.sitePackages}";
  nativeCheckInputs = with python3Packages; [
    pytest-asyncio
    pytestCheckHook
  ];
  meta.mainProgram = "linux-voice-assistant";
}
