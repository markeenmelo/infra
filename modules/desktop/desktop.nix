{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
  inherit (config.fleet) domain;
in
{
  flake.modules.nixos.home-manager = {
    imports = [ inputs.home-manager.nixosModules.home-manager ];
    home-manager = {
      backupFileExtension = "backup";
      overwriteBackup = true;
      useGlobalPkgs = true;
      useUserPackages = true;
      sharedModules = [ { manual.manpages.enable = false; } ];
    };
  };

  flake.modules.nixos.desktop =
    { config, pkgs, ... }:
    {
      home-manager.users.marcos.imports = [
        homeManager.dev
        homeManager.desktop
      ];
      hardware = {
        firmware = [ pkgs.linux-firmware ];
        bluetooth.enable = true;
        keyboard.qmk = {
          enable = true;
          keychronSupport = true;
        };
      };
      programs.chromium = {
        enable = true;
        extensions = [
          "mnjggcdmjocbbbhaepdhchncahnbgone" # SponsorBlock
          "dphilobhebphkdjbpfohgikllaljmgbn" # SimpleLogin
          "fnaicdffflnofjppbagibeoednhnbjhg" # Floccus
        ];
        extraOpts = {
          AutofillAddressEnabled = false;
          AutofillCreditCardEnabled = false;
          BlockThirdPartyCookies = true;
          BrowserSignin = 0;
          DefaultBrowserSettingEnabled = false;
          DnsOverHttpsMode = "off";
          HttpsOnlyMode = "force_enabled";
          NetworkPredictionOptions = 2;
          PasswordManagerEnabled = false;
          SpellcheckEnabled = false;
          SyncDisabled = true;
          TranslateEnabled = false;
        };
      };
      systemd.tmpfiles.settings.helium."/etc/chromium/policies/managed/00-noctalia.json"."L+".argument =
        "${config.home-manager.users.marcos.xdg.cacheHome}/noctalia/helium.json";
      boot.plymouth.enable = true;
      boot.consoleLogLevel = 3;
      boot.kernelParams = [
        "quiet"
        "udev.log_level=3"
        "systemd.show_status=auto"
      ];
      networking.networkmanager = {
        enable = true;
        connectionConfig."ipv4.dhcp-send-hostname" = false;
      };
      systemd.user.settings.Manager.DefaultTimeoutStopSec = "10s";
      systemd.services = {
        systemd-logind.restartTriggers = [ config.environment.etc."systemd/logind.conf".source ];
        upower = {
          enableStrictShellChecks = true;
          preStart = "printf 1 > /var/lib/upower/charging-threshold-status";
        };
        "btrfs-scrub@".unitConfig.ConditionACPower = true;
        tailscale-exit-node = {
          description = "Route through the vpn-ca exit node by default";
          wantedBy = [
            "multi-user.target"
            "tailscaled-set.service"
          ];
          after = [ "tailscaled-set.service" ];
          wants = [ "tailscaled-set.service" ];
          path = [
            config.services.tailscale.package
            pkgs.jaq
          ];
          enableStrictShellChecks = true;
          restartIfChanged = false;
          script = ''
            for _ in $(seq 30); do
              fault="tailscaled was unreachable or its status unreadable"
              if status=$(tailscale status --json) && state=$(jaq -r '.BackendState // "unknown"' <<< "$status") && [ -n "$state" ]; then
                fault="tailscaled was $state, not Running,"
                if [ "$state" = Running ]; then
                  fault=
                  if ip=$(jaq -r 'first(.Peer[]? | select(.HostName == "vpn-ca" and .Online and .ExitNodeOption) | .TailscaleIPs[0]? // empty)' <<< "$status") && [ -n "$ip" ]; then
                    tailscale set --exit-node="$ip" && exit 0
                    fault="setting vpn-ca ($ip) as the exit node still failed"
                  fi
                fi
              fi
              sleep 10
            done
            if [ -n "$fault" ]; then
              echo "tailscale-exit-node: $fault after 5 minutes; the exit node is left as it was" >&2
              exit 1
            fi
            echo "tailscale-exit-node: vpn-ca was offline or not offering an exit node for 5 minutes; the exit node is left as it was" >&2
          '';
        };
      };
      services.btrfs.autoScrub.interval = "weekly";
      security.rtkit.enable = true;
      services = {
        resolved.enable = true;
        tailscale = {
          useRoutingFeatures = "client";
          extraUpFlags = [ "--reset" ];
          extraSetFlags = [
            "--accept-routes"
            "--exit-node-allow-lan-access"
          ];
        };
        pipewire = {
          enable = true;
          alsa.enable = true;
          pulse.enable = true;
          wireplumber.extraConfig.bluez-no-suspend."monitor.bluez.rules" = [
            {
              matches = [ { "node.name" = "~bluez_output.*"; } ];
              actions.update-props."session.suspend-timeout-seconds" = 0;
            }
          ];
        };
        upower = {
          enable = true;
          criticalPowerAction = "PowerOff";
        };
        logind.settings.Login.HandleLidSwitchExternalPower = "ignore";
        gvfs.enable = true;
        power-profiles-daemon.enable = true;
        speechd.enable = false;
      };
      xdg.sounds.enable = false;
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/etc/NetworkManager/system-connections";
          mode = "0700";
        }
        "/var/lib/NetworkManager"
        "/var/lib/bluetooth"
        "/var/lib/upower"
        "/var/lib/power-profiles-daemon"
        "/var/lib/systemd/backlight"
        "/var/lib/systemd/rfkill"
      ];
    };

  flake.modules.homeManager.desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      pins = map (pin: pin.url) (
        lib.sortOn (pin: pin.position) (lib.attrValues config.programs.zen-browser.profiles.default.pins)
      );
      helium = pkgs.callPackage ../../pkgs/helium.nix {
        src = inputs.helium;
        inherit ((lib.importJSON ../../.tack/pins.lock.json).helium) version;
      };
      heliumData = "${config.xdg.configHome}/net.imput.helium";
    in
    {
      imports = [ "${inputs.luciole}/nix/home-module.nix" ];
      programs.luciole = {
        enable = true;
        package = pkgs.luciole;
        settings.browser = {
          background_opacity = 0.85;
          date_format = "friendly";
          thumbnail_policy = "all";
        };
      };
      home.packages = lib.filter (lib.meta.availableOn pkgs.stdenv.hostPlatform) [
        pkgs.loupe
        helium
        pkgs.wl-clipboard
      ];
      programs.noctalia.settings.theme.templates.user.helium = {
        input_path = "${inputs.noctalia-templates}/chromium-based/color.json";
        output_path = "${config.xdg.cacheHome}/noctalia/helium.json";
        post_hook = ''[ ! -L "${heliumData}/SingletonLock" ] || ${lib.getExe' pkgs.coreutils "timeout"} 5 ${lib.getExe helium} --refresh-platform-policy --no-startup-window || true'';
      };
      home.activation.heliumPrefs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        data="${heliumData}"
        prefs="$data/Default/Preferences"
        if [[ -v DRY_RUN ]]; then
          echo "Would set Helium's layout, split view key, Bitwarden autofill key and extension proxy in $prefs"
        elif [[ ! -f $prefs ]]; then
          :
        elif [[ -L $data/SingletonLock ]]; then
          echo "Helium is running: its preferences are set on the next activation" >&2
        # layout 2: HeliumLayoutType::kVertical, 34057: IDC_NEW_SPLIT_TAB
        elif (umask 077; ${lib.getExe pkgs.jq} --argjson pins ${lib.escapeShellArg (builtins.toJSON pins)} --arg signIn https://auth.${domain}/ --arg bitwarden nngceckbapebfimnlniiiahkandclblb 'def origin: split("/")[:3] | join("/"); .helium.browser += {layout: 2, zen_mode: true, zen_mode_sidebar_pinned: false, zen_mode_top_chrome_pinned: false} | .helium.browser.custom_accelerators."34057".added |= (. // [] | . + ["Control+Alt+KeyV"] | unique) | .extensions.commands |= ((. // {} | with_entries(select(.value.extension != $bitwarden or .value.command_name != "autofill_login"))) + {"linux:Ctrl+Shift+L": {extension: $bitwarden, command_name: "autofill_login", global: false}}) | .helium.services.ext_proxy = true | [.pinned_tabs[]? | select(.url | startswith($signIn) | not)] as $tabs | .pinned_tabs = $tabs + [$pins[] | . as $pin | select(any($tabs[]; (.url | origin) == ($pin | origin)) | not) | {url: .}]' "$prefs" > "$prefs.nix-tmp"); then
          mv "$prefs.nix-tmp" "$prefs"
        else
          rm -f "$prefs.nix-tmp"
          echo "Helium's Preferences is not JSON: it is left as is" >&2
        fi
      '';
      xdg = {
        enable = true;
        userDirs = {
          enable = true;
          createDirectories = true;
        };
      };
    };
}
