{ config, inputs, ... }:
let
  inherit (config.flake.modules.nixos)
    gamemode
    operator-login
    steam
    umbriel
    ;
in
{
  flake.modules.nixos.kid-desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      java = pkgs.temurin-jre-bin-25;
      forgeJava = pkgs.temurin-jre-bin-17;
      prism = pkgs.prismlauncher.override {
        jdks = [
          java
          forgeJava
        ];
      };
      # shortcut: the pack's packHash covers every mod it lists, which no pin can lock, so the pack, Minecraft and the Fabric and Forge loaders are bumped together by hand, with the Minecraft version in the minecraft pins; follow the pack with tack once it can lock a build's hash
      pack = pkgs.callPackage "${inputs.nix-minecraft}/pkgs/tools/fetchModrinthModpack" { } {
        pname = "fabulously-optimized";
        version = "15.0.0";
        url = "https://cdn.modrinth.com/data/1KVo5zza/versions/TB8JallB/Fabulously.Optimized-v15.0.0.mrpack";
        side = "client";
        packHash = "sha256-CEe6rrOrUXwt118rL8QKv22ogGqcPRydu9iZp6CEQ30=";
        postInstall = "rm $out/mods/e4mc*";
      };
      mods = pkgs.symlinkJoin {
        name = "fabulously-optimized-mods";
        paths = [
          "${pack}/mods"
          (pkgs.linkFarm "extra-mods" {
            "mutant-monsters.jar" = inputs.mutant-monsters;
            "puzzles-lib.jar" = inputs.puzzles-lib;
            "worldedit.jar" = inputs.worldedit;
          })
        ];
      };
      memory = {
        MinMemAlloc = 4096;
        MaxMemAlloc = 6144;
      };
      instances.fo = {
        name = "Fabulously Optimized";
        inherit java mods;
        jvmArgs = "-XX:+UseZGC -XX:+AlwaysPreTouch -XX:+UseTransparentHugePages -XX:+UseStringDeduplication";
        minecraft = "26.3";
        loader = {
          uid = "net.fabricmc.fabric-loader";
          version = "0.20.1";
        };
      };
      instances.godzilla = {
        name = "Godzilla";
        java = forgeJava;
        jvmArgs = "";
        mods = pkgs.linkFarm "godzilla-mods" { "greborn.jar" = inputs.greborn; };
        minecraft = "1.20.1";
        loader = {
          uid = "net.minecraftforge";
          version = "47.4.32";
        };
      };
      settings =
        instance:
        pkgs.writeText "instance.cfg" ''
          [General]
          InstanceType=OneSix
          name=${instance.name}
          OverrideJavaLocation=true
          JavaPath=${instance.java}/bin/java
          OverrideMemory=true
          ${lib.generators.toKeyValue { } memory}
          OverrideJavaArgs=true
          JvmArgs=${instance.jvmArgs}
          OverrideNativeWorkarounds=true
          UseNativeOpenAL=true
          OverridePerformance=true
          EnableFeralGamemode=true
        '';
      components =
        instance:
        pkgs.writeText "mmc-pack.json" (
          builtins.toJSON {
            formatVersion = 1;
            components = [
              {
                uid = "net.minecraft";
                version = instance.minecraft;
                important = true;
              }
              instance.loader
            ];
          }
        );
    in
    {
      imports = [
        gamemode
        operator-login
        steam
        umbriel
      ];
      fonts = {
        enableDefaultPackages = false;
        packages = [
          pkgs.dejavu_fonts
          pkgs.noto-fonts-color-emoji
        ];
      };
      services.displayManager.noctalia-greeter = {
        enable = true;
        settings = {
          session.default = "Umbriel";
          user.default = "ian";
        };
      };
      services.greetd.settings.initial_session = {
        user = "ian";
        command = lib.getExe' config.programs.umbriel.package "start-umbriel";
      };
      home-manager.users.ian =
        hm:
        let
          relative = id: "PrismLauncher/instances/${id}";
          instanceDir = id: "${hm.config.xdg.dataHome}/${relative id}";
          game = "${instanceDir "fo"}/.minecraft";
        in
        {
          imports = [ inputs.umbriel.homeModules.default ];
          home.stateVersion = config.system.stateVersion;
          home.packages = [ pkgs.luciole ];
          programs.umbriel = {
            enable = true;
            package = null;
            settings = {
              layout.mode = "stacking";
              appearance.title_bar.mode = "on";
              input.touchpad.gestures = lib.genAttrs [ "three_finger" "four_finger" ] (
                _:
                lib.genAttrs [
                  "up"
                  "down"
                  "left"
                  "right"
                ] (_: "none")
              );
              keybinds =
                let
                  noctalia = args: "spawn ${lib.getExe hm.config.programs.noctalia.package} msg ${args}";
                  key = args: {
                    action = noctalia args;
                    allow_when_locked = true;
                  };
                in
                {
                  "Mod" = noctalia "panel-toggle launcher";
                  "Alt+Tab" = noctalia "window-switcher hold";
                  "Alt+F4" = {
                    action = "window-close";
                    repeat = false;
                  };
                  "XF86AudioRaiseVolume" = key "volume-up";
                  "XF86AudioLowerVolume" = key "volume-down";
                  "XF86AudioMute" = {
                    action = noctalia "volume-mute";
                    allow_when_locked = true;
                    repeat = false;
                  };
                  "XF86MonBrightnessUp" = key "brightness-up";
                  "XF86MonBrightnessDown" = key "brightness-down";
                };
            };
          };
          programs.noctalia = {
            enable = true;
            systemd.enable = true;
            settings = {
              idle.behavior = {
                screen-off = {
                  timeout = 600;
                  action = "screen_off";
                };
                suspend = {
                  timeout = 1800;
                  action = "command";
                  command = "${lib.getExe' pkgs.procps "pgrep"} -f 'nix-daemon --[s]tdio' >/dev/null || ${lib.getExe' config.systemd.package "systemctl"} suspend";
                };
              };
              wallpaper.default.path = "${../../assets/wallpaper.jpg}";
              shell.session.actions = [
                {
                  action = "shutdown";
                  shortcut = "1";
                }
                {
                  action = "reboot";
                  shortcut = "2";
                }
              ];
              bar.default = {
                start = [ "launcher" ];
                center = [ "clock" ];
                end = [
                  "tray"
                  "bluetooth"
                  "volume"
                  "brightness"
                  "battery"
                  "session"
                ];
              };
              dock = {
                enabled = true;
                pinned = [
                  "brave-origin"
                  "steam"
                  "minecraft"
                  "godzilla"
                  "dev.noctalia.luciole"
                ];
              };
            };
          };
          xdg.desktopEntries.minecraft = {
            name = "Minecraft";
            exec = "${lib.getExe prism} --launch fo";
            icon = "${pkgs.runCommand "minecraft.svg" { }
              "cp ${pkgs.papirus-icon-theme}/share/icons/Papirus/64x64/apps/minecraft.svg $out"
            }";
            categories = [ "Game" ];
          };
          xdg.desktopEntries.godzilla = {
            name = "Godzilla";
            exec = "${lib.getExe prism} --launch godzilla";
            icon = "${pkgs.runCommand "godzilla.png" { }
              "${lib.getExe pkgs.unzip} -p ${inputs.greborn} logo.png > $out"
            }";
            categories = [ "Game" ];
          };
          programs.prismlauncher = {
            enable = true;
            package = prism;
            settings = {
              Language = "en_US";
              ApplicationTheme = "system";
              JavaPath = "${java}/bin/java";
              inherit (memory) MinMemAlloc MaxMemAlloc;
            };
          };
          xdg.dataFile = lib.mkMerge [
            (lib.mapAttrs' (
              id: instance: lib.nameValuePair "${relative id}/.minecraft/mods" { source = instance.mods; }
            ) instances)
            { "${relative "fo"}/.minecraft/resourcepacks".source = "${pack}/resourcepacks"; }
          ];
          home.activation.minecraftInstance =
            hm.lib.hm.dag.entryBetween [ "linkGeneration" ] [ "writeBoundary" ]
              (
                lib.concatStrings (
                  lib.mapAttrsToList (id: instance: ''
                    mkdir -p ${instanceDir id}/.minecraft
                    touch ${instanceDir id}/instance.cfg
                    ${lib.getExe pkgs.crudini} --ini-options=nospace --merge ${instanceDir id}/instance.cfg < ${settings instance}
                    install -m 644 ${components instance} ${instanceDir id}/mmc-pack.json
                  '') instances
                )
                + ''
                  [ -e ${game}/config ] || { cp -r ${pack}/config ${game}/config; chmod -R u+w ${game}/config; }
                ''
              );
        };
      users.users.ian = {
        isNormalUser = true;
        uid = 1001;
        description = "Ian";
        extraGroups = [
          "audio"
          "video"
          "input"
          "gamemode"
        ];
      };
      preservation.preserveAt."/persist".directories = [
        {
          directory = "/home/ian";
          user = "ian";
          group = "users";
          mode = "0700";
        }
        "/var/lib/bluetooth"
        "/var/lib/NetworkManager"
      ];
      programs.brave = {
        enable = true;
        package = pkgs.brave-origin;
        policies = {
          DnsOverHttpsMode = "off";
          TorDisabled = true;
          BraveVPNDisabled = true;
          ExtensionInstallBlocklist = [ "*" ];
        };
      };
      services.upower = {
        enable = true;
        criticalPowerAction = "PowerOff";
      };
      services.gvfs.enable = true;
      security.polkit.extraConfig = lib.mkBefore ''
        polkit.addRule(function (action, subject) {
          if (subject.user == "ian" && action.id.indexOf("org.freedesktop.NetworkManager.") == 0) {
            return polkit.Result.NO;
          }
        });
      '';
      hardware = {
        graphics.enable = true;
        bluetooth.enable = true;
      };
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
      };
      systemd.services.bedtime = {
        description = "Power off for the night";
        serviceConfig.ExecStart = "${config.systemd.package}/bin/systemctl poweroff";
        startAt = [
          "*-*-* 13:00:00"
          "*-*-* 20:00:00"
        ];
      };
      nix.settings = {
        max-jobs = 0;
        allowed-users = [ "ian" ];
      };
    };
}
