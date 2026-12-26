{ config, lib }:
name: enabled: check:
lib.foldlAttrs (
  acc: host: nixos:
  lib.recursiveUpdate acc {
    ${(check host nixos).system}."${name}-${host}" = check host nixos;
  }
) { } (lib.filterAttrs (_: enabled) config.flake.nixosConfigurations)
