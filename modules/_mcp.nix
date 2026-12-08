{ lib, domain }:
pkgs:
let
  grafana = {
    args = [
      "--disable-write"
      "--enabled-tools=search,datasource,prometheus,loki,alerting,dashboard,folder,annotations,navigation,api"
    ];
    url = "https://grafana.${domain}";
  };
in
(pkgs.formats.json { }).generate "mcp.json" {
  mcpServers = {
    nixos = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-nixos;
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
    fetch = {
      type = "stdio";
      command = lib.getExe pkgs.mcp-server-fetch;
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
