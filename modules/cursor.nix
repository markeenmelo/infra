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
    nixos.cursor =
      { pkgs, ... }:
      {
        environment.systemPackages = [
          inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.cursor-agent
        ];
      };

    homeManager.cursor =
      { pkgs, ... }:
      {
        home.file = lib.mkMerge [
          { ".cursor/mcp.json".source = (pkgs.formats.json { }).generate "mcp.json" (mcp pkgs); }
          (lib.mapAttrs' (
            skill: _:
            lib.nameValuePair ".cursor/skills/${skill}" { source = "${inputs.ponytail}/skills/${skill}"; }
          ) (lib.filterAttrs (_: type: type == "directory") (builtins.readDir "${inputs.ponytail}/skills")))
        ];
      };
  };
}
