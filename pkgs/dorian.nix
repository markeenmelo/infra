{
  src,
  py-cord-src,
  py-cord-version,
  lib,
  python3,
  writeShellApplication,
}:
let
  # shortcut: nixpkgs has no py-cord, so this builds it from its pin; use nixpkgs' package and drop the pin once it ships one
  py-cord = python3.pkgs.buildPythonPackage {
    pname = "py-cord";
    version = py-cord-version;
    pyproject = true;

    src = py-cord-src;
    unpackCmd = "tar xzf $curSrc";

    postPatch = ''
      substituteInPlace pyproject.toml \
        --replace-fail 'setuptools>=77.0.3,<=80.9.0' 'setuptools>=77.0.3' \
        --replace-fail 'setuptools-scm>=9.2,<=9.2.2' 'setuptools-scm>=9.2'
    '';

    build-system = with python3.pkgs; [
      setuptools
      setuptools-scm
    ];

    dependencies = with python3.pkgs; [
      aiohttp
      typing-extensions
    ];

    env.SETUPTOOLS_SCM_PRETEND_VERSION = py-cord-version;

    doCheck = false;

    pythonImportsCheck = [
      "discord"
      "discord.commands"
    ];

    meta = {
      description = "Python wrapper for the Discord API (Pycord)";
      homepage = "https://pycord.dev";
      license = lib.licenses.mit;
    };
  };
  python = python3.withPackages (_: [ py-cord ]);
in
writeShellApplication {
  name = "dorian";
  text = ''exec ${python}/bin/python ${src}/dorian.py "$@"'';
}
