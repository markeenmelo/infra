{
  fleet.hosts.bastion.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      fleet.renderDevice = "/dev/dri/igpu";
      hardware = {
        firmware = [ pkgs.linux-firmware ];
        cpu.intel.updateMicrocode = true;
        graphics = {
          enable = true;
          extraPackages = [
            pkgs.intel-compute-runtime
            pkgs.intel-media-driver
            pkgs.vpl-gpu-rt
          ];
        };
      };
      services.udev.extraRules = ''
        SUBSYSTEM=="drm", KERNEL=="renderD*", DRIVERS=="i915|xe", TAG+="systemd", SYMLINK+="${lib.removePrefix "/dev/" config.fleet.renderDevice}"
      '';
      boot = {
        # shortcut: nixpkgs' it87 installs over the in-tree it87.ko.xz, drop when nixpkgs installs it under updates/
        extraModulePackages = [
          (config.boot.kernelPackages.it87.overrideAttrs (old: {
            makeFlags = old.makeFlags ++ [ "INSTALL_MOD_DIR=updates" ];
            postInstall = (old.postInstall or "") + ''
              ls $out/lib/modules/*/updates/it87.ko*
            '';
          }))
        ];
        kernelModules = [
          "it87"
          "it87_wdt"
        ];
        kernelParams = [
          "ahci.mask_port_ext=0xf"
          "ahci.mobile_lpm_policy=3"
        ];
        blacklistedKernelModules = [
          "iTCO_wdt"
          "intel_oc_wdt"
        ];
      };
      nix = {
        nrBuildUsers = config.nix.settings.max-jobs;
        settings = {
          max-jobs = 2;
          cores = 2;
        };
      };
      systemd = {
        settings.Manager.RuntimeWatchdogSec = "30s";
        services.nix-daemon.serviceConfig = {
          AllowedCPUs = "2-5";
          CPUWeight = 20;
          MemoryHigh = "27%";
          MemoryMax = "30%";
          MemorySwapMax = 0;
          OOMPolicy = "continue";
          OOMScoreAdjust = 500;
        };
      };
    };
}
