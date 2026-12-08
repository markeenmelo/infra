{
  config,
  inputs,
  lib,
  ...
}:
let
  mcp = import ./_mcp.nix {
    inherit (config.fleet) domain;
    inherit lib;
  };
in
{
  flake.modules.homeManager.pi =
    { config, pkgs, ... }:
    {
      programs.pi-coding-agent = {
        enable = true;
        package = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.pi;
        settings = {
          enableInstallTelemetry = false;
          defaultProvider = "kimi-coding";
          defaultModel = "k3.1-pro";
          packages = [ "${inputs.ponytail}" ];
        };
      };
      home.file = {
        "${config.programs.pi-coding-agent.configDir}/mcp.json".source =
          (pkgs.formats.json { }).generate "mcp.json"
            (mcp pkgs);
        "${config.programs.pi-coding-agent.configDir}/skills/typesafe-ai".source =
          "${inputs.typesafe-skills}/skills/typesafe-ai";
      };
    };
}
