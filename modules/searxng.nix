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
  flake.modules.nixos.desktop.programs.chromium = {
    defaultSearchProviderEnabled = true;
    defaultSearchProviderSearchURL = "https://${hostname}/search?q={searchTerms}";
  };

  flake.modules.nixos.searxng =
    {
      config,
      lib,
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
          # shortcut: Brave's web results link to its own /go/v1 redirects (searxng#6967), drop once the pin includes searxng#6971, which disables it upstream
          engines = [
            {
              name = "brave";
              disabled = true;
            }
          ];
        };
      };
      systemd.services.searx-init = {
        enableStrictShellChecks = true;
        script = lib.mkBefore ''
          SEARX_SECRET_KEY=$(od -An -tx1 -N32 /dev/urandom | tr -d " \n")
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
