{
  flake.modules.nixos.base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      boot.kernelPackages = lib.mkDefault (
        if config.boot.supportedFilesystems.zfs or false || config.hardware.nvidia.enabled then
          pkgs.linuxPackages
        else
          pkgs.linuxPackages_latest
      );
    };
}
