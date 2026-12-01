let
  port = 8012;
in
{
  flake.modules.nixos.llama =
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
        # shortcut: no API key, and the server answers any web origin, so a page in the operator's browser can run completions; add `api-key-file` from sops once a client is configured to send it
        settings = {
          inherit port;
          ctx-size = 16384;
          parallel = 1;
          jinja = true;
          no-slots = true;
          no-webui = true;
        };
      };
      systemd.services.llama-cpp = {
        wantedBy = lib.mkForce [ ];
        unitConfig.ConditionPathExists = config.services.llama-cpp.settings.model;
        serviceConfig = {
          IPAddressDeny = "any";
          IPAddressAllow = "localhost";
        };
      };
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
