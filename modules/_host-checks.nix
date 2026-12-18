{ config, lib }:
name: enabled: check:
lib.foldlAttrs (
  acc: host: nixos:
  lib.recursiveUpdate acc {
    ${nixos.config.nixpkgs.hostPlatform.system}."${name}-${host}" = check host nixos;
  }
) { } (lib.filterAttrs (_: enabled) config.flake.nixosConfigurations)
