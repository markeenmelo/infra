let
  port = 8012;
  model = "/games/models/default.gguf";
in
{
  flake.modules.nixos.llama =
    { lib, pkgs, ... }:
    {
      services.llama-cpp = {
        enable = true;
        package = pkgs.llama-cpp.override {
          cudaSupport = true;
          cudaPackages = pkgs.cudaPackages_13_5;
        };
        settings = {
          inherit port model;
          n-gpu-layers = 999;
          ctx-size = 8192;
          jinja = true;
        };
      };
      systemd.services.llama-cpp = {
        wantedBy = lib.mkForce [ ];
        unitConfig = {
          RequiresMountsFor = model;
          ConditionPathExists = model;
        };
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
