{ config, inputs, ... }:
let
  inherit (config.fleet) domain phoneAddresses;
  port = 8971;
  rtspPort = 8554;
  go2rtcPort = 1984;
  mqttPort = 1883;
  streams = {
    tapo = "FRIGATE_TAPO_MAIN";
    tapo_sub = "FRIGATE_TAPO_SUB";
  };
  secrets = {
    FRIGATE_TAPO_MAIN = "frigate-main";
    FRIGATE_TAPO_SUB = "frigate-sub";
  };
in
{
  flake.modules.nixos.frigate =
    {
      config,
      lib,
      pkgs,
      utils,
      ...
    }:
    let
      gpu = "${utils.escapeSystemdPath config.fleet.renderDevice}.device";
      model = pkgs.callPackage ../../pkgs/yolov9-onnx.nix {
        src = inputs.yolov9;
        weights = inputs.yolov9-s;
      };
      credentials = lib.mapAttrsToList (
        name: secret: "${name}:${config.sops.secrets.${secret}.path}"
      ) secrets;
    in
    {
      # the ids that own scratch/frigate, allocated by the old generation
      users.users.frigate.uid = 968;
      users.groups.frigate.gid = 964;
      sops.secrets = lib.genAttrs (lib.attrValues secrets) (_: {
        restartUnits = [
          "frigate.service"
          "go2rtc.service"
        ];
      });
      fileSystems."/var/cache/frigate" = {
        fsType = "tmpfs";
        options = [
          "size=1g"
          "mode=0750"
          "nosuid"
          "nodev"
          "noexec"
        ];
      };
      services = {
        frigate = {
          enable = true;
          hostname = "frigate.${domain}";
          vaapiDriver = "iHD";
          preCheckConfig = "export FRIGATE_TAPO_MAIN=rtsp://127.0.0.1:554/main FRIGATE_TAPO_SUB=rtsp://127.0.0.1:554/sub";
          settings = {
            auth.enabled = false;
            proxy = {
              header_map = {
                user = "remote-user";
                role = "remote-groups";
                role_map.admin = [ "people" ];
              };
              logout_url = "https://auth.${domain}/logout";
            };
            mqtt = {
              enabled = true;
              host = "127.0.0.1";
              port = mqttPort;
            };
            logger.logs."frigate.app" = "warning";
            telemetry.version_check = false;
            detectors.ov = {
              type = "openvino";
              device = "GPU";
            };
            model = {
              model_type = "yolo-generic";
              width = 320;
              height = 320;
              input_tensor = "nchw";
              input_dtype = "float";
              path = "${model}/model.onnx";
              labelmap_path = "${model}/labelmap.txt";
            };
            ffmpeg = {
              path = pkgs.jellyfin-ffmpeg;
              hwaccel_args = "preset-intel-qsv-h264";
            };
            detect = {
              enabled = true;
              fps = 5;
            };
            objects.track = [ "person" ];
            record = {
              enabled = true;
              continuous.days = 7;
              alerts.retain = {
                days = 30;
                mode = "all";
              };
              detections.retain = {
                days = 30;
                mode = "all";
              };
            };
            snapshots = {
              enabled = true;
              retain.default = 30;
            };
            go2rtc.streams = lib.mapAttrs (_: variable: "{${variable}}") streams;
            cameras.tapo = {
              zones.person_area = {
                coordinates = "0,1,0.997,0.997,0.999,0.199,0.754,0.167,0.451,0.198,0.21,0.288,0.152,0.337,0.13,0.201,0.002,0.358";
                objects = [ "person" ];
                inertia = 5;
              };
              review = {
                alerts.required_zones = [ "person_area" ];
                detections.required_zones = [ "person_area" ];
              };
              snapshots.required_zones = [ "person_area" ];
              ffmpeg.inputs = [
                {
                  path = "rtsp://127.0.0.1:${toString rtspPort}/tapo";
                  input_args = "preset-rtsp-restream";
                  roles = [ "record" ];
                }
                {
                  path = "rtsp://127.0.0.1:${toString rtspPort}/tapo_sub";
                  input_args = "preset-rtsp-restream";
                  roles = [ "detect" ];
                }
              ];
              ffmpeg.output_args.record = "preset-record-generic";
              live.streams.Main = "tapo";
            };
          };
        };
        mosquitto = {
          enable = true;
          persistence = false;
          listeners = [
            {
              address = "127.0.0.1";
              port = mqttPort;
              omitPasswordAuth = true;
              settings.allow_anonymous = true;
              acl = [ "topic readwrite #" ];
            }
          ];
        };
        go2rtc = {
          enable = true;
          settings = {
            api.listen = "127.0.0.1:${toString go2rtcPort}";
            rtsp.listen = "127.0.0.1:${toString rtspPort}";
            webrtc.listen = "";
            srtp.listen = "";
            log.level = "fatal";
            streams = lib.mapAttrs (_: variable: "\${${variable}}") streams;
          };
        };
        nginx = {
          virtualHosts.${config.services.frigate.hostname}.listen = [
            {
              addr = "127.0.0.1";
              inherit port;
            }
          ];
          appendConfig = lib.mkForce "";
        };
      };
      fleet.web.apps.frigate = {
        inherit port;
        forwardAuth = true;
      };
      services.authelia.instances.main.settings.access_control.rules = [
        {
          domain = [ config.services.frigate.hostname ];
          networks = [ "${lib.head phoneAddresses}/32" ];
          policy = "bypass";
        }
        {
          domain = [ config.services.frigate.hostname ];
          subject = [ "user:marcos" ];
          policy = "two_factor";
        }
      ];
      fleet.loopbackGuards = {
        frigate = {
          ports = [
            go2rtcPort
            5001
            5002
            8082
          ];
          users = [
            "frigate"
            "nginx"
          ];
        };
        frigate-home-assistant = {
          ports = [
            5000
            rtspPort
          ];
          users = [
            "frigate"
            "hass"
            "nginx"
          ];
        };
        mqtt = {
          ports = [ mqttPort ];
          users = [
            "frigate"
            "hass"
          ];
        };
      };
      systemd.tmpfiles.rules = [ "d /run/frigate-log 0750 root frigate -" ];
      systemd.services = {
        frigate = {
          wants = [
            gpu
            "mosquitto.service"
          ];
          after = [
            gpu
            "mosquitto.service"
          ];
          unitConfig.RequiresMountsFor = "/var/lib/frigate";
          # AV_LOG_FATAL
          environment.OPENCV_FFMPEG_LOGLEVEL = "8";
          serviceConfig = {
            BindReadOnlyPaths = [ "-/run/frigate-log:/dev/shm/logs/frigate" ];
            KillMode = "mixed";
            TimeoutStopSec = "30s";
            LoadCredential = credentials;
          };
        };
        # shortcut: the NixOS module has no s6 to write the file Frigate's Logs page reads, so this copies the journal there; drop it once nixpkgs or Frigate provides that file or reads the journal
        frigate-log = {
          wantedBy = [ "frigate.service" ];
          before = [ "frigate.service" ];
          partOf = [ "frigate.service" ];
          path = [
            config.systemd.package
            pkgs.jq
          ];
          script = ''
            set -o pipefail
            journalctl --follow --lines=2000 --output=json --unit=frigate.service |
              jq -r --unbuffered 'select(.MESSAGE | type == "string") | "\(.__REALTIME_TIMESTAMP | tonumber / 1000000 | strflocaltime("%Y-%m-%d %H:%M:%S"))  \(.MESSAGE)"'
          '';
          serviceConfig = {
            StandardOutput = "truncate:/run/frigate-log/current";
            RuntimeMaxSec = "1d";
            Restart = "always";
            DynamicUser = true;
            SupplementaryGroups = [ "systemd-journal" ];
          };
        };
        go2rtc.serviceConfig.LoadCredential = credentials;
      };
    };
}
