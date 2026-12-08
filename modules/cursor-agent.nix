{
  config,
  inputs,
  lib,
  ...
}:
let
  mcpConfig = import ./_mcp.nix {
    inherit (config.fleet) domain;
    inherit lib;
  };
in
{
  flake.modules = {
    nixos.cursor-agent =
      { pkgs, ... }:
      let
        hook = script: [
          {
            command = "${lib.getExe pkgs.nodejs} ${inputs.ponytail}/hooks/${script}";
            timeout = 15;
          }
        ];
      in
      {
        environment = {
          systemPackages = [ inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.cursor-agent ];
          etc."cursor/hooks.json".source = (pkgs.formats.json { }).generate "cursor-hooks.json" {
            version = 1;
            hooks = {
              sessionStart = hook "ponytail-activate.js";
              beforeSubmitPrompt = hook "ponytail-mode-tracker.js";
            };
          };
        };
      };

    homeManager.cursor-agent =
      { pkgs, ... }:
      {
        home.file.".cursor/mcp.json".source = mcpConfig pkgs;
      };
  };
}
