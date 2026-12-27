{
  lib,
  cacert,
  curl,
  runCommand,
  writeShellScriptBin,
  java,
  version,
  hash,
}:
let
  jvm = lib.getExe' java "java";
  libraries =
    runCommand "forge-server-${version}-libraries"
      {
        nativeBuildInputs = [
          cacert
          curl
        ];
        outputHashMode = "recursive";
        outputHash = hash;
      }
      ''
        curl -sSfo installer.jar https://maven.minecraftforge.net/net/minecraftforge/forge/${version}/forge-${version}-installer.jar
        mkdir server
        ${jvm} -jar installer.jar --installServer server
        mv server/libraries "$out"
      '';
  args = runCommand "forge-server-${version}-args" { } ''
    sed -E 's#(^|[ :=])libraries#\1${libraries}#g' ${libraries}/net/minecraftforge/forge/${version}/unix_args.txt > "$out"
  '';
in
writeShellScriptBin "minecraft-server" ''exec ${jvm} "$@" @${args} nogui''
