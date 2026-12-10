{ config, inputs, ... }:
let
  inherit (config.fleet) domain;
  port = 8971;
  rtspPort = 8554;
  go2rtcPort = 1984;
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
      model = pkgs.callPackage ../pkgs/yolov9-onnx.nix {
        src = inputs.yolov9;
        weights = inputs.yolov9-s;
      };
      credentials = lib.mapAttrsToList (
        name: secret: "${name}:${config.sops.secrets.${secret}.path}"
      ) secrets;
    in
    {
      nixpkgs.overlays = [
        (_: prev: {
          frigate =
            let
              # shortcut: grain's test_execution_summary_with_logging fails at the pinned nixpkgs, leaving keras (tensorflow.keras) uncached; drop once cache.nixos.org has grain
              python313Packages = prev.python313Packages.overrideScope (
                _: super: {
                  grain = super.grain.overridePythonAttrs (old: {
                    disabledTests = old.disabledTests ++ [ "test_execution_summary_with_logging" ];
                  });
                }
              );
            in
            # shortcut: pybind11 3.1.0 runs keep_alive before overload matching (pybind11#6183), breaking ov.Tensor(type, shape); drop once nixpkgs ships a fixed pybind11
            (prev.frigate.override { inherit python313Packages; }).overrideAttrs (old: {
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
            logger.logs."frigate.app" = "warning";
            detectors.ov = {
              type = "openvino";
              device = "GPU";
            };
            model = {
              model_type = "yolo-generic";
              width = model.size;
              height = model.size;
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
              fps = 3;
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
      fleet.web.apps.frigate.port = port;
      fleet.loopbackGuards.frigate = {
        ports = [
          go2rtcPort
          5000
          5001
          5002
          8082
          rtspPort
        ];
        users = [
          "frigate"
          "nginx"
        ];
      };
      systemd.services = {
        frigate = {
          wants = [ gpu ];
          after = [ gpu ];
          unitConfig.RequiresMountsFor = "/var/lib/frigate";
          serviceConfig = {
            KillMode = "mixed";
            TimeoutStopSec = "30s";
            LoadCredential = credentials;
          };
        };
        go2rtc.serviceConfig.LoadCredential = credentials;
      };
    };
}
