{ config, ... }:
let
  inherit (config.fleet) domain;
  port = 8888;
  hostname = "search.${domain}";
in
{
  flake.modules.homeManager.desktop.programs.zen-browser.policies.SearchEngines = {
    Add = [
      {
        Name = "SearXNG";
        URLTemplate = "https://${hostname}/search?q={searchTerms}";
        Method = "GET";
      }
    ];
    Default = "SearXNG";
  };

  flake.modules.nixos.searxng =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      services.searx = {
        enable = true;
        settings = {
          server = {
            inherit port;
            bind_address = "127.0.0.1";
            base_url = "https://${hostname}/";
            secret_key = "$SEARX_SECRET_KEY";
          };
          search.formats = [
            "html"
            "json"
          ];
        };
      };
      systemd.services.searx-init = {
        enableStrictShellChecks = true;
        script = lib.mkBefore ''
          SEARX_SECRET_KEY=$(${lib.getExe pkgs.pwgen} -s 64 1)
          export SEARX_SECRET_KEY
        '';
      };
      fleet = {
        web.apps.search = { inherit port; };
        loopbackGuards.searxng = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
      };
    };
}
