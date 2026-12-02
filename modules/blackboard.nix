{ inputs, ... }:
{
  flake.modules.nixos.blackboard =
    { pkgs, ... }:
    {
      environment.systemPackages = [
        (pkgs.callPackage ../pkgs/blackboard-mcp.nix { src = inputs.blackboard-mcp; })
      ];
    };
}
