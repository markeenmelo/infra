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
  flake.modules = {
    nixos.grok =
      { pkgs, ... }:
      {
        environment = {
          systemPackages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.grok ];
          etc."grok/managed_config.toml".source = (pkgs.formats.toml { }).generate "managed_config.toml" {
            mcp_servers = (mcp pkgs).mcpServers;
            plugins.enabled = [ "ponytail" ];
            cli.auto_update = false;
            features.telemetry = "off";
          };
        };
      };

    homeManager.grok = {
      home.file.".grok/plugins/ponytail".source = "${inputs.ponytail}/skills";
    };
  };
}
