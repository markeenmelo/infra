{ lib, domain }:
pkgs:
let
  grafana = {
    args = [
      "--disable-write"
      "--enabled-tools=search,datasource,prometheus,loki,alerting,dashboard,folder,annotations,navigation"
    ];
    url = "https://grafana.${domain}";
  };
in
{
  mcpServers = {
    nixos = {
      type = "stdio";
      # shortcut: this fastmcp 3.4.7 test expects a client record without the issuer field its mcp now adds; drop once nixpkgs' fastmcp builds
      command = lib.getExe (
        pkgs.mcp-nixos.override (old: {
          python3Packages = old.python3Packages.overrideScope (
            _: prev: {
              fastmcp = prev.fastmcp.overridePythonAttrs (old: {
                disabledTests = old.disabledTests ++ [ "test_storage_data_structure" ];
              });
            }
          );
        })
      );
    };
    grafana = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-grafana;
      inherit (grafana) args;
      env = {
        GRAFANA_URL = grafana.url;
        GRAFANA_SERVICE_ACCOUNT_TOKEN = "\${GRAFANA_SERVICE_ACCOUNT_TOKEN}";
      };
    };
    searxng = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-searxng;
      env.SEARXNG_URL = "https://search.${domain}";
    };
    opentofu = {
      type = "stdio";
      command = lib.getExe pkgs.opentofu-mcp-server;
    };
    github = {
      type = "stdio";
      command = lib.getExe pkgs.github-mcp-server;
      args = [
        "stdio"
        "--read-only"
        "--toolsets"
        "context,repos,issues,pull_requests"
      ];
      env.GITHUB_PERSONAL_ACCESS_TOKEN = "\${GITHUB_PERSONAL_ACCESS_TOKEN}";
    };
  };
}
