{
  fetchPypi,
  lib,
  python3,
}:
let
  giteapy = python3.pkgs.buildPythonPackage (finalAttrs: {
    pname = "giteapy";
    version = "1.0.8";
    pyproject = true;
    src = fetchPypi {
      inherit (finalAttrs) pname version;
      hash = "sha256-IHjIAqRia/MR6RHJacNLfRn76RdeKRDhllsk/2kiFHA=";
    };
    build-system = [ python3.pkgs.setuptools ];
    dependencies = with python3.pkgs; [
      certifi
      python-dateutil
      six
      urllib3
    ];
    doCheck = false;
    pythonImportsCheck = [ "giteapy" ];
  });
in
# shortcut: the build-pin patch and pythonRelaxDeps match 0.51.0 only, so this stays out of pins and moves by hand with a build of bastion; add it to pins once its dependencies stop being pinned exactly or nixpkgs packages it
python3.pkgs.buildPythonApplication (finalAttrs: {
  pname = "pr-agent";
  version = "0.51.0";
  pyproject = true;
  src = fetchPypi {
    pname = "pr_agent";
    inherit (finalAttrs) version;
    hash = "sha256-ntiLZPd8MordftTeJAxgCTf7OxE/pKu0GmLtTB7Hwic=";
  };
  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail '"setuptools==84.2.1", "wheel==0.48.0"' '"setuptools", "wheel"'
  '';
  build-system = with python3.pkgs; [
    setuptools
    wheel
  ];
  pythonRelaxDeps = [
    "dynaconf"
    "gunicorn"
    "langfuse"
    "litellm"
    "loguru"
    "opentelemetry-api"
    "opentelemetry-exporter-otlp-proto-http"
    "opentelemetry-sdk"
    "prometheus-client"
    "pydantic"
    "pydantic-settings"
    "regex"
    "tenacity"
    "tiktoken"
    "urllib3"
  ];
  dependencies =
    with python3.pkgs;
    [
      aiohttp
      anthropic
      certifi
      dynaconf
      fastapi
      filelock
      gitpython
      gunicorn
      html2text
      jinja2
      langfuse
      litellm
      loguru
      openai
      opentelemetry-api
      opentelemetry-exporter-otlp-proto-http
      opentelemetry-sdk
      prometheus-client
      pydantic
      pydantic-settings
      pyjwt
      pyyaml
      regex
      starlette
      starlette-context
      tenacity
      tiktoken
      ujson
      unidiff
      urllib3
      uvicorn
      uvicorn-worker
    ]
    ++ [ giteapy ];
  doCheck = false;
  pythonImportsCheck = [
    "pr_agent.cli"
    "pr_agent.git_providers.gitea_provider"
  ];
  meta = {
    description = "AI pull request reviewer (Qodo's PR-Agent)";
    homepage = "https://github.com/qodo-ai/pr-agent";
    license = lib.licenses.mit;
    mainProgram = "pr-agent";
  };
})
