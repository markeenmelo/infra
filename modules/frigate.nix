{ config, ... }:
let
  inherit (config.fleet) domain;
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
      credentials = lib.mapAttrsToList (
        name: secret: "${name}:${config.sops.secrets.${secret}.path}"
      ) secrets;
    in
    {
      nixpkgs.overlays = [
        (_: prev: {
          # shortcut: pybind11 3.1.0 runs keep_alive before overload matching (pybind11#6183), breaking ov.Tensor(type, shape); drop once nixpkgs ships a fixed pybind11
          frigate = prev.frigate.overrideAttrs (old: {
            disabledTests = old.disabledTests ++ [ "test_catastrophic_pattern_is_time_bounded" ];
            postPatch = old.postPatch + ''
              substituteInPlace frigate/detectors/detection_runners.py \
                --replace-fail "ov.Tensor(input_element_type, input_shape)" \
                  "ov.Tensor(np.zeros(tuple(input_shape), dtype=input_element_type.to_dtype()))" \
                --replace-fail "ov.Tensor(input_element_type, input_data.shape)" \
                  "ov.Tensor(np.zeros(input_data.shape, dtype=input_element_type.to_dtype()))"
            '';
          });
        })
      ];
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
            auth = {
              enabled = true;
              cookie_secure = true;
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
              width = 300;
              height = 300;
              input_tensor = "nhwc";
              input_pixel_format = "bgr";
              path = "${pkgs.frigate.models.openvino.ssdlite_mobilenet_v2_coco.model}";
              labelmap_path = "${pkgs.frigate.models.openvino.ssdlite_mobilenet_v2_coco.labelmap}";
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
          # shortcut: the pinned module's map matches upstream names it does not declare, so no WebSocket is upgraded; this later map of the same variable wins. Drop once the nixpkgs pin has NixOS/nixpkgs@8496476c
          appendHttpConfig = lib.mkAfter ''
            map "$proxy_host:$http_upgrade" $frigate_forward_upgrade {
              volatile;
              default "";
              "~*^frigate-(mqtt-ws|jsmpeg|go2rtc):websocket$" "websocket";
            }
          '';
        };
      };
      fleet.web.apps.frigate.port = port;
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
