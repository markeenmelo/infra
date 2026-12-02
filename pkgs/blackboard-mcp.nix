{
  src,
  lib,
  playwright-driver,
  python3,
}:
python3.pkgs.buildPythonApplication {
  pname = "blackboard-mcp";
  version = (lib.importTOML "${src}/pyproject.toml").project.version;
  pyproject = true;
  inherit src;

  build-system = [ python3.pkgs.setuptools ];

  dependencies = with python3.pkgs; [
    mcp_1
    httpx
    beautifulsoup4
    playwright
  ];

  makeWrapperArgs = [
    "--set"
    "PLAYWRIGHT_BROWSERS_PATH"
    "${playwright-driver.browsers}"
    "--set-default"
    "BB_BROWSER_CHANNEL"
    ""
  ];

  nativeCheckInputs = [ python3.pkgs.pytestCheckHook ];

  preInstallCheck = "export HOME=$(mktemp -d)";

  pythonImportsCheck = [ "blackboard_mcp.server" ];

  meta = {
    description = "Blackboard Learn Ultra courses, deadlines and file sync over MCP or the command line";
    homepage = "https://github.com/Mattlo0546/blackboard-mcp";
    license = lib.licenses.mit;
    mainProgram = "blackboard-mcp";
  };
}
