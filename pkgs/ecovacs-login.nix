{
  buildHomeAssistantComponent,
  fetchpatch,
  home-assistant,
  jq,
}:
buildHomeAssistantComponent {
  owner = "home-assistant";
  domain = "ecovacs";
  inherit (home-assistant) version src;

  sourceRoot = "source/homeassistant/components/ecovacs";

  prePatch = ''
    tar --extract --gzip --file ${home-assistant.sdist} --strip-components 4 --wildcards "*/homeassistant/components/ecovacs/translations"
  '';

  # shortcut: replaces Home Assistant's own ecovacs with an unmerged login fix (home-assistant/core#199055), drop it once a release can log in
  patches = [
    (fetchpatch {
      url = "https://github.com/home-assistant/core/commit/b41e37cf9bf514c02e02be592f1aa11a28d1b333.patch";
      includes = [ "homeassistant/components/ecovacs/*" ];
      hash = "sha256-SIOSOVhKyCKa93CIXHpwyEaTsU6lB+eLNua8xbJ80TI=";
    })
  ];

  patchFlags = [ "-p4" ];

  nativeBuildInputs = [ jq ];

  postPatch = ''
    jq '.version = "${home-assistant.version}"' manifest.json > manifest.json.new
    mv manifest.json.new manifest.json
  '';

  dependencies = with home-assistant.python3Packages; [
    deebot-client
    py-sucks
  ];
}
