{ config, inputs, ... }:
let
  inherit (config.flake.modules) homeManager;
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
      nixpkgs.config.allowUnfreePackages = [ "spotify" ];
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
          "eimadpbcbfnmbkopoojfekhnkhdbieeh" # Dark Reader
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
      networking.modemmanager.enable = false;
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
      osConfig,
      pkgs,
      ...
    }:
    let
      spotifyColors = "${config.xdg.cacheHome}/noctalia/spicetify/noctalia.js";
      inherit (osConfig.fonts.fontconfig) defaultFonts;
      sans = lib.head defaultFonts.sansSerif;
      mono = lib.head defaultFonts.monospace;
    in
    {
      imports = [
        inputs.luciole.homeModules.default
        inputs.spicetify-nix.homeManagerModules.default
      ];
      assertions = [
        {
          assertion =
            lib.versions.majorMinor config.programs.luciole.package.version
            == lib.versions.majorMinor (lib.importJSON ../.tack/pins.lock.json).luciole.version;
          message = "Luciole's Home Manager module comes from the luciole pin and its package from nixpkgs (${config.programs.luciole.package.version}): move the frozen pin only to nixpkgs' minor release";
        }
      ];
      home.packages = lib.filter (lib.meta.availableOn pkgs.stdenv.hostPlatform) [
        pkgs.loupe
        pkgs.papers
        pkgs.telegram-desktop
        pkgs.whatsapp-electron
        (config.programs.spicetify.spicedSpotify.overrideAttrs (old: {
          postInstall = old.postInstall + ''
            extension=$out/share/spotify/Apps/xpui/extensions/noctalia.js
            test -f "$extension"
            ln -sf ${spotifyColors} "$extension"
          '';
        }))
        inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.paseo-desktop
        (inputs.hermes-agent.packages.${pkgs.stdenv.hostPlatform.system}.desktop.override {
          hermesAgent = pkgs.writeShellScriptBin "hermes" ''
            echo "hermes-desktop: Hermes runs only on the hermes guest; connect to its Webapp address" >&2
            exit 1
          '';
        })
        (pkgs.callPackage ../pkgs/helium.nix {
          src = inputs.helium;
          inherit ((lib.importJSON ../.tack/pins.lock.json).helium) version;
        })
        pkgs.wl-clipboard
      ];
      home.activation.heliumPrefs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        data="${config.xdg.configHome}/net.imput.helium"
        prefs="$data/Default/Preferences"
        if [[ -v DRY_RUN ]]; then
          echo "Would set Helium's layout and extension proxy in $prefs"
        elif [[ ! -f $prefs ]]; then
          :
        elif [[ -L $data/SingletonLock ]]; then
          echo "Helium is running: its preferences are set on the next activation" >&2
        # layout 2: HeliumLayoutType::kVertical
        elif (umask 077; ${lib.getExe pkgs.jq} '.helium.browser += {layout: 2, zen_mode: true, zen_mode_sidebar_pinned: false, zen_mode_top_chrome_pinned: false} | .helium.services.ext_proxy = true' "$prefs" > "$prefs.nix-tmp"); then
          mv "$prefs.nix-tmp" "$prefs"
        else
          rm -f "$prefs.nix-tmp"
          echo "Helium's Preferences is not JSON: it is left as is" >&2
        fi
      '';
      programs = {
        luciole = {
          enable = true;
          package = pkgs.luciole;
        };
        vesktop = {
          enable = true;
          vencord = {
            themes.fonts = ''
              :root {
                --font: "${sans}";
                --font-code: "${mono}";
              }
            '';
            settings.enabledThemes = [
              "fonts.css"
              "noctalia.css"
            ];
          };
        };
        noctalia.settings.theme.templates.user.telegram = {
          input_path = "${inputs.noctalia-templates}/telegram/telegram.tdesktop-theme";
          output_path = "$XDG_CONFIG_HOME/telegram-desktop/themes/noctalia.tdesktop-theme";
        };
        noctalia.settings.theme.templates.user.vesktop = {
          input_path = ../assets/vesktop-noctalia.css;
          output_path = "$XDG_CONFIG_HOME/vesktop/themes/noctalia.css";
        };
        spicetify.enabledExtensions = [
          {
            src = pkgs.writeTextDir "noctalia.js" "";
            name = "noctalia.js";
          }
        ]
        ++ (with inputs.spicetify-nix.legacyPackages.${pkgs.stdenv.hostPlatform.system}.extensions; [
          keyboardShortcut
          hidePodcasts
          showQueueDuration
          fullAlbumDate
        ]);
        noctalia.settings.theme.templates.user.spicetify = {
          input_path = ../assets/spicetify-noctalia.js;
          output_path = spotifyColors;
        };
      };
      xdg = {
        enable = true;
        userDirs = {
          enable = true;
          createDirectories = true;
        };
      };
    };
}
