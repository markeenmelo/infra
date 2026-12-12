{ config, inputs, ... }:
let
  inherit (config.fleet) domain hosts;
  livekit = {
    signal = 7880;
    tcp = 7881;
    udp = {
      from = 50000;
      to = 50099;
    };
    key = "xuxulo";
  };
  secret = {
    sopsFile = ../secrets/shared/livekit.yaml;
    key = "secret";
  };
  port = 3010;
  group = "xuxulo";
  countries = [
    "CA"
    "US"
    "BR"
    "NL"
  ];
  players = {
    santhiago = "Santhiago";
    henrique = "Henrique";
    herlon = "Herlon";
    helio = "Helio";
  };
in
{
  flake.modules.nixos.xuxulo =
    { config, lib, ... }:
    {
      imports = [ inputs.xuxulo.nixosModules.default ];
      sops = {
        secrets.livekit-secret = {
          inherit (secret) sopsFile key;
          restartUnits = [ "xuxulo.service" ];
        };
        templates."xuxulo-livekit.env" = {
          content = ''
            LIVEKIT_API_KEY='${livekit.key}'
            LIVEKIT_API_SECRET='${config.sops.placeholder.livekit-secret}'
          '';
          restartUnits = [ "xuxulo.service" ];
        };
      };
      services.xuxulo = {
        enable = true;
        inherit port;
        livekit = {
          url = "wss://video.${domain}";
          environmentFile = config.sops.templates."xuxulo-livekit.env".path;
        };
      };
      fleet = {
        people = lib.mkMerge [
          (lib.mapAttrs (_: displayname: {
            inherit displayname;
            oidc = false;
            groups = [ group ];
          }) players)
          {
            marcos.groups = [ group ];
            santhiago.groups = [ "keeper" ];
          }
        ];
        web.apps.xuxulo = {
          inherit port countries;
          public = true;
          forwardAuth = true;
          media = true;
        };
        web.apps.video = {
          address = hosts.edge.tailnetAddress;
          port = livekit.signal;
          public = true;
          inherit countries;
        };
        web.apps.auth = {
          public = true;
          inherit countries;
        };
        loopbackGuards.xuxulo = {
          ports = [ port ];
          users = [ config.services.caddy.user ];
        };
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ "xuxulo.${domain}" ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
        {
          domain = [ "xuxulo.${domain}" ];
          subject = [ "group:${group}" ];
          policy = "one_factor";
        }
      ];
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/var/lib/private/xuxulo";
          configureParent = true;
          parent.mode = "0700";
        }
      ];
    };

  flake.modules.nixos.livekit =
    { config, ... }:
    {
      sops = {
        secrets.livekit-secret = {
          inherit (secret) sopsFile key;
          restartUnits = [ "livekit.service" ];
        };
        templates.livekit-keys = {
          content = "${livekit.key}: ${config.sops.placeholder.livekit-secret}";
          restartUnits = [ "livekit.service" ];
        };
      };
      services.livekit = {
        enable = true;
        keyFile = config.sops.templates.livekit-keys.path;
        settings = {
          port = livekit.signal;
          rtc = {
            tcp_port = livekit.tcp;
            port_range_start = livekit.udp.from;
            port_range_end = livekit.udp.to;
            node_ip = hosts.edge.publicAddress;
          };
        };
      };
      networking.firewall = {
        allowedTCPPorts = [ livekit.tcp ];
        allowedUDPPortRanges = [ livekit.udp ];
        extraInputRules = ''
          iifname "${config.services.tailscale.interfaceName}" ip saddr ${hosts.bastion.tailnetAddress} tcp dport ${toString livekit.signal} accept
        '';
      };
    };
}
