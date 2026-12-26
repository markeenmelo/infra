let
  port = 8283;
  root = "/srv/wallos";
  uid = 366;
in
{
  flake.modules.nixos.wallos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      image = pkgs.dockerTools.pullImage {
        imageName = "docker.io/bellamy/wallos";
        imageDigest = "sha256:2c85a159fb26e8ceb5941663a7135a9493faafce84d2e85a92b2161bb62698a5";
        hash = "sha256-IEIIZYezPR4qtlRYGmBJY/PLZ5FGwnUtVTnNN8JQOJ8=";
        finalImageTag = "6.2.1";
        arch = "amd64";
      };
      dir = mode: {
        d = {
          user = "wallos";
          group = "wallos";
          inherit mode;
        };
      };
    in
    {
      users.users.wallos = {
        isSystemUser = true;
        group = "wallos";
        inherit uid;
      };
      users.groups.wallos.gid = uid;
      virtualisation.oci-containers.containers.wallos = {
        imageFile = image;
        image = "${image.imageName}:${image.imageTag}";
        environment = {
          TZ = config.time.timeZone;
          PUID = toString uid;
          PGID = toString uid;
        };
        ports = [ "127.0.0.1:${toString port}:80" ];
        volumes = [
          "${root}/db:/var/www/html/db"
          "${root}/logos:/var/www/html/images/uploads/logos"
        ];
        extraOptions = [ "--security-opt=no-new-privileges" ];
      };
      networking.nftables.tables.podman-forward = {
        family = "inet";
        content = ''
          chain forward {
            type filter hook forward priority -200; policy accept;
            # shortcut: drops every new forward into podman0, not only Wallos's; match its address once a second container joins podman0
            oifname "podman0" ct state new drop
          }
        '';
      };
      systemd.services.podman-wallos = {
        unitConfig.RequiresMountsFor = root;
        serviceConfig.ExecStartPre = [
          "+${lib.getExe' config.systemd.package "systemd-tmpfiles"} --create --prefix=${root}"
        ];
      };
      systemd.tmpfiles.settings.wallos = {
        ${root} = dir "0700";
        "${root}/db" = dir "0755";
        "${root}/logos" = dir "0755";
      };
      fleet = {
        web.apps.wallos = {
          inherit port;
          localClients = [ "root" ];
        };
        loopbackGuards = {
          wallos-bridge = {
            interface = "podman0";
            ports = [ 80 ];
            users = [
              config.services.caddy.user
              "root"
            ];
          };
        };
      };
    };
}
