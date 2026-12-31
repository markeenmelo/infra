{
  fetchurl,
  jdk25_headless,
  runCommand,
  unzip,
  writeText,
  fabricApi,
  loader,
  minecraft,
  port,
}:
let
  client = fetchurl {
    name = "minecraft-client-${minecraft}.jar";
    url = "https://piston-data.mojang.com/v1/objects/e877b6a07acd633fb3bb475002175cec036e7b87/client.jar";
    hash = "sha256-RQjQBjI/JPoCh2MQwZLXOa9WUW6yWQAKxQ8JCaaMmi0=";
  };
  fabricLoader = fetchurl {
    url = "https://maven.fabricmc.net/net/fabricmc/fabric-loader/${loader}/fabric-loader-${loader}.jar";
    hash = "sha256-0MWgguB0EKr/neerGWqmtCNgAocPm6OtXBJg/M5REK0=";
  };
  metadata = writeText "fabric.mod.json" (
    builtins.toJSON {
      schemaVersion = 1;
      id = "open-to-lan";
      version = "1.0.0";
      environment = "client";
      entrypoints.client = [ "OpenToLan" ];
      depends = {
        inherit minecraft;
        fabric-networking-api-v1 = "*";
      };
    }
  );
in
runCommand "open-to-lan-${minecraft}.jar"
  {
    nativeBuildInputs = [
      jdk25_headless
      unzip
    ];
  }
  ''
    unzip -p ${client} version.json | grep -F '"id": "${minecraft}"'
    unzip -qj ${fabricApi} 'META-INF/jars/*' -d api
    mkdir mod
    cp ${metadata} mod/fabric.mod.json
    substitute ${../assets/OpenToLan.java} OpenToLan.java --replace-fail @port@ ${toString port}
    javac -proc:none -cp "${client}:${fabricLoader}:api/*" -d mod OpenToLan.java
    jar --create --file "$out" --date 1980-01-01T00:00:02Z -C mod .
  ''
