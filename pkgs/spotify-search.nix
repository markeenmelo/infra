{
  buildHomeAssistantComponent,
  home-assistant,
  jq,
}:
buildHomeAssistantComponent {
  owner = "home-assistant";
  domain = "spotify";
  inherit (home-assistant) version src;

  sourceRoot = "source/homeassistant/components/spotify";

  prePatch = ''
    tar --extract --gzip --file ${home-assistant.sdist} --strip-components 4 --wildcards "*/homeassistant/components/spotify/translations"
  '';

  # shortcut: replaces Home Assistant's own spotify, which cannot search and so cannot play by voice, and always plays on the tablet; drop it once a release can search, and name the tablet in a script then
  patches = [ ../assets/spotify-search.patch ];

  patchFlags = [ "-p4" ];

  nativeBuildInputs = [ jq ];

  postPatch = ''
    jq '.version = "${home-assistant.version}"' manifest.json > manifest.json.new
    mv manifest.json.new manifest.json
  '';

  dependencies = [ home-assistant.python3Packages.spotifyaio ];
}
