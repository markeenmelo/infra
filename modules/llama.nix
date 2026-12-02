{ config, lib, ... }:
let
  inherit (config.fleet) hosts;
  port = config.fleet.llamaPort;
  context = config.fleet.llamaContext;
  socket = "/run/llama-cpp/llama.sock";
in
{
  options.fleet.llamaPort = lib.mkOption {
    type = lib.types.port;
    description = "Port where a host with the `llama` module takes requests for its local model, on loopback and on its tailnet address; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.llama`.";
  };
  config.fleet.llamaPort = 8012;
  options.fleet.llamaContext = lib.mkOption {
    type = lib.types.ints.positive;
    description = "Context, in tokens, the local model serves each request with; pi's provider entry for it declares the same window.";
  };
  config.fleet.llamaContext = 32768;

  config.flake.modules.nixos.llama =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      services.llama-cpp = {
        enable = true;
        package = pkgs.llama-cpp.override {
          cudaSupport = true;
          cudaPackages = pkgs.cudaPackages_13_5;
        };
        # shortcut: no API key, and the server answers any web origin, so a page in the browser of a host that reaches the port can run completions; add `api-key-file` from sops once a client is configured to send it
        settings = {
          host = socket;
          ctx-size = context;
          parallel = 1;
          jinja = true;
          no-slots = true;
          no-webui = true;
          sleep-idle-seconds = 600;
        };
      };
      systemd.services.llama-cpp = {
        unitConfig = {
          WantsMountsFor = config.services.llama-cpp.settings.model;
          ConditionPathExists = config.services.llama-cpp.settings.model;
        };
        serviceConfig = {
          RuntimeDirectory = "llama-cpp";
          IPAddressDeny = "any";
        };
      };
      systemd.sockets.llama-proxy = {
        description = "Requests for the local model";
        wantedBy = [ "sockets.target" ];
        listenStreams = [
          "127.0.0.1:${toString port}"
          "${hosts.${config.networking.hostName}.tailnetAddress}:${toString port}"
          "/run/llama-proxy.sock"
        ];
        socketConfig = {
          FreeBind = true;
          SocketUser = "marcos";
          SocketMode = "0600";
        };
      };
      systemd.services.llama-proxy = {
        description = "Pass requests to the local model";
        serviceConfig = {
          ExecStart = "${config.systemd.package}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min ${socket}";
          IPAddressDeny = "any";
          CapabilityBoundingSet = "CAP_DAC_OVERRIDE";
          RestrictAddressFamilies = "AF_UNIX";
          SystemCallFilter = [
            "@system-service"
            "~@privileged"
          ];
          SystemCallArchitectures = "native";
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          NoNewPrivileges = true;
          PrivateDevices = true;
          PrivateTmp = true;
          ProtectClock = true;
          ProtectControlGroups = true;
          ProtectHome = true;
          ProtectHostname = true;
          ProtectKernelLogs = true;
          ProtectKernelModules = true;
          ProtectKernelTunables = true;
          ProtectSystem = "strict";
          RestrictNamespaces = true;
          RestrictRealtime = true;
          RestrictSUIDSGID = true;
        };
      };
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
        port
      ];
      fleet.loopbackGuards.llama = {
        ports = [ port ];
        users = [ "marcos" ];
      };
      nixpkgs.config.allowUnfreePackages = [
        "cuda_nvrtc"
        "libcublas"
        "cuda_crt"
        "libnvvm"
        "cuda_nvcc"
        "cuda_cudart"
        "cuda_nvml_dev"
        "cccl"
      ];
    };
}
