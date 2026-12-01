{ config, lib, ... }:
let
  inherit (config.fleet) hosts;
  port = config.fleet.llamaPort;
  socket = "/run/llama-cpp/llama.sock";
in
{
  options.fleet.llamaPort = lib.mkOption {
    type = lib.types.port;
    description = "Port where a host with the `llama` module takes requests for its local model, on loopback and on its tailnet address; the `tofu` app hands it to `opentofu/tailscale` as `fleet_llama_port`.";
  };
  config.fleet.llamaPort = 8012;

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
          ctx-size = 16384;
          parallel = 1;
          jinja = true;
          no-slots = true;
          no-webui = true;
        };
      };
      systemd.services.llama-cpp = {
        wantedBy = lib.mkForce [ ];
        unitConfig = {
          ConditionPathExists = config.services.llama-cpp.settings.model;
          StopWhenUnneeded = true;
        };
        serviceConfig = {
          RuntimeDirectory = "llama-cpp";
          IPAddressDeny = "any";
          ExecStartPost = "${lib.getExe pkgs.bash} -c 'until ${lib.getExe pkgs.curl} -sf -o /dev/null --unix-socket ${socket} http://localhost/health; do sleep 0.5; done'";
          TimeoutStartSec = "5min";
          Restart = lib.mkForce "no";
        };
      };
      systemd.sockets.llama-proxy = {
        description = "Requests for the local model, which load it";
        wantedBy = [ "sockets.target" ];
        listenStreams = [
          "127.0.0.1:${toString port}"
          "${hosts.${config.networking.hostName}.tailnetAddress}:${toString port}"
        ];
        socketConfig.FreeBind = true;
      };
      systemd.services.llama-proxy = {
        description = "Pass requests to the local model and unload it when idle";
        wants = [ "llama-cpp.service" ];
        after = [ "llama-cpp.service" ];
        serviceConfig = {
          ExecStart = "${config.systemd.package}/lib/systemd/systemd-socket-proxyd --exit-idle-time=10min ${socket}";
          IPAddressDeny = "any";
          NoNewPrivileges = true;
          PrivateTmp = true;
          ProtectHome = true;
          ProtectSystem = "strict";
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
