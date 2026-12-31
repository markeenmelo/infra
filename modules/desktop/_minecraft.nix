{ inputs, pkgs }:
rec {
  # shortcut: the pack's packHash covers every mod it lists, which no pin can lock, so the pack, Minecraft and the Fabric and Forge loaders are bumped together by hand, with the Minecraft version in the minecraft pins; follow the pack with tack once it can lock a build's hash
  pack = pkgs.callPackage "${inputs.nix-minecraft}/pkgs/tools/fetchModrinthModpack" { } {
    pname = "fabulously-optimized";
    version = "15.0.0";
    url = "https://cdn.modrinth.com/data/1KVo5zza/versions/TB8JallB/Fabulously.Optimized-v15.0.0.mrpack";
    side = "client";
    packHash = "sha256-CEe6rrOrUXwt118rL8QKv22ogGqcPRydu9iZp6CEQ30=";
    postInstall = "rm $out/mods/e4mc*";
  };
  fo = {
    java = pkgs.temurin-jre-bin-25;
    minecraft = "26.3";
    loader = "0.20.1";
    mods = pkgs.linkFarm "fabric-mods" {
      "effortless-building.jar" = inputs.effortless-building;
      "friends-and-foes.jar" = inputs.friends-and-foes;
      "immersive-aircraft.jar" = inputs.immersive-aircraft;
      "macaws-furniture.jar" = inputs.macaws-furniture;
      "mutant-monsters.jar" = inputs.mutant-monsters;
      "naturalist.jar" = inputs.naturalist;
      "puzzles-lib.jar" = inputs.puzzles-lib;
      "worldedit.jar" = inputs.worldedit;
    };
  };
  godzilla = {
    java = pkgs.temurin-jre-bin-17;
    minecraft = "1.20.1";
    loader = "47.4.32";
    mods = pkgs.linkFarm "godzilla-mods" {
      "architectury.jar" = inputs.architectury;
      "fossils-and-archeology.jar" = inputs.fossils-and-archeology;
      "geckolib.jar" = inputs.geckolib;
      "greborn.jar" = inputs.greborn;
      "kubejs.jar" = inputs.kubejs;
      "more-hitboxes.jar" = inputs.more-hitboxes;
      "rhino.jar" = inputs.rhino;
      "terrablender.jar" = inputs.terrablender;
    };
  };
}
