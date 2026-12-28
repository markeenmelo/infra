{ config, ... }:
{
  fleet.hosts.bastion.tailnetAddress = "100.105.158.109";
  fleet.hosts.bastion.lan = {
    address = "192.168.2.2";
    gateway = "192.168.2.1";
    mac = "6c:1f:f7:56:0a:10";
    syslogPort = 5514;
    gameCache = "192.168.2.3";
    routes = {
      homelab = "192.168.2.0/24";
      iot = "192.168.4.0/24";
      kids = "192.168.20.0/24";
    };
  };
  fleet.hosts.bastion.module = {
    imports = with config.flake.modules.nixos; [
      server
      operator-login
      lan-proxy
      public-proxy
      crowdsec-engine
      authelia
      lldap
      immich
      frigate
      opencloud
      jellyfin
      arr
      jobops
      invidious
      minuspod
      opodsync
      searxng
      miniflux
      sparkyfitness
      mealie
      home-assistant
      wallos
      actual
      backups
      builder
      garage
      niks3
      opentofu-state
      vpn-exit
      monitoring
      homepage
      agents
      hermes
      radicale
      forgejo
      forgejo-runner
      renovate
      dorian
      xuxulo
      secure-boot
      fan2go
      lancache
      minecraft
    ];
    system.stateVersion = "26.05";
  };
}
