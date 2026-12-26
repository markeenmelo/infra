{
  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      latest = pkgs.linuxPackages_latest;
      broken = drv: drv.meta.broken or false;
      zfsBroken =
        config.boot.supportedFilesystems.zfs or false
        && broken latest.${config.boot.zfs.package.kernelModuleAttribute};
      nvidiaBroken =
        config.hardware.nvidia.enabled
        && broken (
          if config.hardware.nvidia.open == true then
            latest.nvidiaPackages.stable.open
          else
            latest.nvidiaPackages.stable
        );
    in
    {
      boot.kernelPackages = lib.mkDefault (
        if zfsBroken || nvidiaBroken then pkgs.linuxPackages else latest
      );
      assertions = [
        {
          assertion =
            !config.hardware.nvidia.enabled
            ||
              config.hardware.nvidia.package.version == config.boot.kernelPackages.nvidiaPackages.stable.version;
          message = "kernel.nix falls back from the newest kernel only when nvidiaPackages.stable is broken there; teach it the driver hardware.nvidia.package now names";
        }
      ];
    };
}
