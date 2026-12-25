{
  config,
  inputs,
  lib,
  ...
}:
let
  port = config.fleet.voicePort;
in
{
  options.fleet.voicePort = lib.mkOption {
    type = lib.types.port;
    description = "Port on surface's tailnet address where its voice assistant takes Home Assistant's connection; the `tofu` app hands it to `opentofu/tailscale` as `fleet.ports.voice`.";
  };
  config.fleet.voicePort = 6053;

  config.fleet.hosts.surface.module =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      assistant = pkgs.callPackage ../../../pkgs/linux-voice-assistant.nix { inherit inputs; };
      profiles = pkgs.alsa-ucm-conf.overrideAttrs (old: {
        postPatch = (old.postPatch or "") + ''
          substituteInPlace ucm2/Intel/chtrt5645/HiFi.conf \
            --replace-fail "ASUSTeK.*T101HA" "ASUSTeK.*T101HA|MicrosoftCorporation-Surface3-"
        '';
      });
      environment.ALSA_CONFIG_UCM2 = "${profiles}/share/alsa/ucm2";
      volume = pkgs.writeShellScript "volume" ''
        XDG_RUNTIME_DIR=/run/user/$(${lib.getExe' pkgs.coreutils "id"} -u) \
          exec ${lib.getExe' pkgs.wireplumber "wpctl"} set-volume -l 1 @DEFAULT_AUDIO_SINK@ "$1"
      '';
    in
    {
      nixpkgs.config.allowUnfreePackages = [ "soloist" ];
      environment.systemPackages = [ pkgs.soloist ];
      security.rtkit.enable = true;
      services.pipewire = {
        enable = true;
        alsa.enable = true;
        pulse.enable = true;
        wireplumber.extraConfig.volume."wireplumber.settings"."device.routes.default-sink-volume" = 1.0;
      };
      services.triggerhappy = {
        enable = true;
        user = "kiosk";
        extraConfig = ''
          KEY_VOLUMEUP 1 ${volume} 5%+
          KEY_VOLUMEUP 2 ${volume} 5%+
          KEY_VOLUMEDOWN 1 ${volume} 5%-
          KEY_VOLUMEDOWN 2 ${volume} 5%-
        '';
      };
      networking.firewall.interfaces.${config.services.tailscale.interfaceName}.allowedTCPPorts = [
        port
      ];
      systemd.user.services = {
        pipewire = { inherit environment; };
        wireplumber = { inherit environment; };
        music = {
          description = "Spotify speaker";
          wantedBy = [ "default.target" ];
          unitConfig = {
            ConditionUser = "kiosk";
            StartLimitIntervalSec = 0;
          };
          serviceConfig = {
            StateDirectory = "soloist";
            StateDirectoryMode = "0700";
            CacheDirectory = "soloist";
            ExecStart = "${lib.getExe pkgs.soloist} --device-name Surface --initial-volume 100 --cache-size 1000 --data-dir %S/soloist";
            Restart = "always";
            RestartSec = 30;
          };
        };
        voice = {
          description = "Voice assistant for Home Assistant";
          enableStrictShellChecks = true;
          wantedBy = [ "default.target" ];
          unitConfig = {
            ConditionUser = "kiosk";
            StartLimitIntervalSec = 0;
          };
          preStart = ''
            mkdir -p "$STATE_DIRECTORY/wakewords"
            ln -sfn ${assistant}/${pkgs.python3.sitePackages}/wakewords/internal "$STATE_DIRECTORY/wakewords/internal"
          '';
          serviceConfig = {
            StateDirectory = "voice";
            StateDirectoryMode = "0700";
            ExecStart = lib.escapeShellArgs [
              (lib.getExe assistant)
              "--name"
              "Surface"
              "--host"
              "0.0.0.0"
              "--port"
              port
              "--network-interface"
              "wlp1s0"
              "--preferences-file"
              "%S/voice/preferences.json"
              "--wake-word-root-dir"
              "%S/voice/wakewords"
              "--wake-model"
              "hey_jarvis"
              "--enable-encryption"
              "--enable-zeroconf"
              "0"
              "--enable-volume-hardware-sync"
              "1"
              "--enable-sendspin-bridge"
              "0"
              "--disable-peripheral-api"
            ];
            Restart = "always";
            RestartSec = 5;
          };
        };
      };
    };
}
