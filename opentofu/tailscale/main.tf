terraform {
  required_version = ">= 1.10"
  required_providers {
    tailscale = {
      source  = "tailscale/tailscale"
      version = "~> 0.30.0"
    }
  }
  backend "pg" {}
  encryption {
    key_provider "pbkdf2" "operator" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "operator" {
      keys = key_provider.pbkdf2.operator
    }
    state {
      method   = method.aes_gcm.operator
      enforced = true
    }
    plan {
      method   = method.aes_gcm.operator
      enforced = true
    }
  }
}

variable "state_passphrase" {
  description = "Passphrase the state and plan encryption key is derived from."
  type        = string
  sensitive   = true
}

variable "fleet_hosts" {
  description = "Tailnet address per fleet host, from fleet.hosts.*.tailnetAddress; the tofu app sets it."
  type        = map(string)
}

variable "fleet_telemetry" {
  description = "Bastion ports each host pushes its telemetry to, from fleet.hosts.*.telemetry, null where a host pushes nothing; the tofu app sets it."
  type        = map(object({ metrics = number, logs = number }))
}

variable "fleet_game_cache" {
  description = "Bastion's game cache address and the download names DNS sends to it, from fleet.hosts.bastion.lan.gameCache and modules/_game-cache-names.nix; the tofu app sets it."
  type = object({
    address = string
    names   = list(string)
  })
}

variable "fleet_routes" {
  description = "LAN subnets bastion routes for the tailnet, by name, from fleet.hosts.*.lan.routes; the tofu app sets it."
  type        = map(string)
}

variable "fleet_lan" {
  description = "LAN facts per wired fleet host, from fleet.hosts.*.lan; the tofu app sets it."
  type        = map(object({ gateway = string }))
}

variable "fleet_cache_port" {
  description = "Port of bastion's Harmonia cache, from fleet.cachePort; the tofu app sets it."
  type        = number
}

variable "fleet_nix_cache_port" {
  description = "Bastion port where niks3 serves the binary cache and takes uploads, from fleet.nixCachePort; the tofu app sets it."
  type        = number
}

variable "fleet_garage_port" {
  description = "Bastion port of Garage's S3 API, where the binary cache redirects NAR downloads, from fleet.garagePort; the tofu app sets it."
  type        = number
}

variable "fleet_public_port" {
  description = "Bastion port that terminates TLS for the connections the edge passes through, from fleet.publicPort; the tofu app sets it."
  type        = number
}

variable "fleet_bans_port" {
  description = "Bastion port where CrowdSec serves ban decisions to the edge's firewall bouncer, from fleet.bansPort; the tofu app sets it."
  type        = number
}

variable "fleet_paseo_port" {
  description = "Port of the Paseo daemon on the agents guest, from fleet.paseoPort; the tofu app sets it."
  type        = number
}

variable "fleet_agents_grafana_port" {
  description = "Bastion port that serves Grafana alone, for the agents guest, from fleet.agentsGrafanaPort; the tofu app sets it."
  type        = number
}

variable "fleet_llama_port" {
  description = "Port of the local model on beast, from fleet.llamaPort; the tofu app sets it."
  type        = number
}

variable "fleet_state_port" {
  description = "Bastion port of the PostgreSQL that holds OpenTofu state; the tofu app sets it."
  type        = number
}

variable "fleet_operators" {
  description = "Fleet hosts the operator runs OpenTofu from, which reach the state database; the tofu app sets it."
  type        = list(string)
}

variable "fleet_domain" {
  description = "The fleet's domain, from fleet.domain; the tofu app sets it."
  type        = string
}

locals {
  domain    = var.fleet_domain
  bastion   = var.fleet_hosts.bastion
  telemetry = { for host, ports in var.fleet_telemetry : host => values(ports) if ports != null }
  # grafite is an admin device outside the fleet
  hosts = merge({
    grafite = "100.91.224.11"
  }, var.fleet_hosts)
  admin_clients = concat(var.fleet_operators, ["grafite"])
  nix_cache     = ["bastion:${var.fleet_nix_cache_port}", "bastion:${var.fleet_garage_port}"]
  operators     = var.fleet_operators
  enrollment = {
    thinkpad = ["tag:admin-client"]
    beast    = ["tag:admin-client"]
    edge     = ["tag:server"]
    bastion  = ["tag:server", "tag:bastion"]
    ca       = ["tag:vpn-exit"]
    us       = ["tag:vpn-exit"]
    br       = ["tag:vpn-exit"]
    agents   = ["tag:agent"]
    inspiron = ["tag:kid"]
  }
  tagged = {
    bastion = { id = "nRazrRf2yE11CNTRL", tags = ["tag:server", "tag:bastion"] }
    grafite = { id = "na2EEFHL1i11CNTRL", tags = ["tag:admin-client"] }
    ca      = { id = "nU9a9LCnEk11CNTRL", tags = ["tag:vpn-exit"] }
    us      = { id = "n3NiToiLaf11CNTRL", tags = ["tag:vpn-exit"] }
    br      = { id = "nK6m9STc3Y11CNTRL", tags = ["tag:vpn-exit"] }
  }

  policy = {
    tagOwners = {
      "tag:infra-provisioner" = ["autogroup:admin"]
      "tag:admin-client"      = ["tag:infra-provisioner"]
      "tag:server"            = ["tag:infra-provisioner"]
      "tag:bastion"           = ["tag:infra-provisioner"]
      "tag:vpn-exit"          = ["tag:infra-provisioner"]
      "tag:ci"                = ["tag:infra-provisioner"]
      "tag:agent"             = ["tag:infra-provisioner"]
      "tag:kid"               = ["tag:infra-provisioner"]
    }
    groups = { "group:members" = ["naralidy.anjos@gmail.com", "markeenmelo@github"] }
    hosts  = local.hosts
    autoApprovers = {
      exitNode = ["tag:vpn-exit"]
      routes   = { for lan in values(var.fleet_routes) : lan => ["tag:bastion"] }
    }
    grants = concat([for host, ports in local.telemetry : { src = [host], dst = ["bastion"], ip = [for port in ports : "tcp:${port}"] }], [
      { src = ["tag:admin-client"], dst = ["tag:server", "tag:admin-client", "tag:agent", "tag:kid"], ip = ["tcp:22"] },
      { src = ["tag:kid"], dst = ["bastion"], ip = ["tcp:${var.fleet_cache_port}"] },
      { src = ["tag:admin-client"], dst = ["tag:agent"], ip = ["tcp:${var.fleet_paseo_port}"] },
      { src = ["tag:agent"], dst = ["bastion"], ip = ["tcp:443", "tcp:${var.fleet_agents_grafana_port}"] },
      { src = ["thinkpad", "tag:agent"], dst = ["beast"], ip = ["tcp:${var.fleet_llama_port}"] },
      { src = ["edge"], dst = ["bastion"], ip = ["tcp:${var.fleet_public_port}", "tcp:${var.fleet_bans_port}"] },
      { src = local.operators, dst = ["bastion"], ip = ["tcp:${var.fleet_state_port}"] },
      { src = concat(local.admin_clients, ["tag:ci"]), dst = ["bastion"], ip = ["tcp:${var.fleet_cache_port}"] },
      { src = concat(local.admin_clients, ["tag:kid"]), dst = ["bastion"], ip = ["tcp:${var.fleet_nix_cache_port}", "tcp:${var.fleet_garage_port}"] },
      { src = concat(local.admin_clients, ["group:members"]), dst = ["bastion"], ip = ["tcp:443", "udp:443"] },
      { src = local.admin_clients, dst = [var.fleet_lan.bastion.gateway], ip = ["tcp:443"] },
      { src = local.admin_clients, dst = [var.fleet_routes.iot, var.fleet_routes.kids], ip = ["*"] },
      { src = concat(local.admin_clients, ["group:members"]), dst = ["${var.fleet_game_cache.address}/32"], ip = ["tcp:80", "tcp:443"] },
      { src = ["tag:admin-client", "tag:server", "group:members"], dst = ["bastion"], ip = ["tcp:53", "udp:53"] },
      { src = ["tag:admin-client", "group:members"], dst = ["autogroup:internet"], ip = ["*"] },
    ])
    tests = concat([for host, ports in local.telemetry : { src = host, proto = "tcp", accept = [for port in ports : "bastion:${port}"], deny = [for port in setsubtract(flatten(values(local.telemetry)), ports) : "bastion:${port}"] }], [
      { src = "tag:admin-client", proto = "tcp", accept = ["tag:server:22", "tag:agent:22", "tag:agent:${var.fleet_paseo_port}", "tag:kid:22"] },
      { src = "tag:kid", proto = "tcp", accept = ["bastion:${var.fleet_cache_port}"], deny = concat(["bastion:22", "bastion:${var.fleet_public_port}", "bastion:${var.fleet_bans_port}", "edge:22", "tag:admin-client:22", "tag:agent:22", "tag:agent:${var.fleet_paseo_port}", "bastion:443", "bastion:${var.fleet_agents_grafana_port}", "bastion:53", "bastion:${var.fleet_state_port}"], [for port in setsubtract(flatten(values(local.telemetry)), flatten([for host, tags in local.enrollment : lookup(local.telemetry, host, []) if contains(tags, "tag:kid")])) : "bastion:${port}"]) },
      { src = "thinkpad", proto = "tcp", accept = concat(local.nix_cache, ["bastion:${var.fleet_cache_port}", "bastion:${var.fleet_state_port}", "${var.fleet_game_cache.address}:80", "${var.fleet_game_cache.address}:443"]) },
      { src = "tag:server", proto = "tcp", deny = ["tag:server:22", "tag:agent:22", "tag:agent:${var.fleet_paseo_port}", "tag:admin-client:22", "tag:kid:22"] },
      { src = "group:members", proto = "tcp", accept = ["${var.fleet_game_cache.address}:80", "${var.fleet_game_cache.address}:443"], deny = ["tag:server:22", "tag:agent:22", "tag:agent:${var.fleet_paseo_port}", "bastion:${var.fleet_agents_grafana_port}", "bastion:${var.fleet_state_port}", "tag:kid:22"] },
      { src = "tag:ci", proto = "tcp", accept = ["bastion:${var.fleet_cache_port}"], deny = ["tag:server:22", "tag:agent:22", "tag:agent:${var.fleet_paseo_port}", "bastion:443", "bastion:${var.fleet_agents_grafana_port}", "tag:admin-client:22", "bastion:${var.fleet_state_port}", "tag:kid:22"] },
      { src = "tag:agent", proto = "tcp", accept = ["bastion:443", "bastion:${var.fleet_agents_grafana_port}"], deny = ["tag:server:22", "tag:admin-client:22", "tag:kid:22", "bastion:${var.fleet_public_port}", "bastion:${var.fleet_bans_port}", "bastion:53", "bastion:${var.fleet_cache_port}", "bastion:${var.fleet_state_port}"] },
      { src = "edge", proto = "tcp", accept = ["bastion:${var.fleet_public_port}", "bastion:${var.fleet_bans_port}"], deny = ["bastion:443", "bastion:${var.fleet_agents_grafana_port}", "bastion:${var.fleet_cache_port}", "bastion:${var.fleet_state_port}"] },
      { src = "thinkpad", proto = "tcp", accept = ["beast:${var.fleet_llama_port}"] },
      { src = "tag:agent", proto = "tcp", accept = ["beast:${var.fleet_llama_port}"], deny = ["beast:22", "thinkpad:${var.fleet_llama_port}"] },
      { src = "tag:server", proto = "tcp", deny = ["beast:${var.fleet_llama_port}"] },
      { src = "tag:kid", proto = "tcp", deny = ["beast:${var.fleet_llama_port}"] },
      { src = "group:members", proto = "tcp", deny = ["beast:${var.fleet_llama_port}"] },
      { src = "beast", proto = "tcp", accept = concat(local.nix_cache, ["bastion:${var.fleet_cache_port}"]) },
      { src = "tag:kid", proto = "tcp", accept = local.nix_cache },
      { src = "tag:agent", proto = "tcp", deny = local.nix_cache },
      { src = "edge", proto = "tcp", deny = local.nix_cache },
    ])
  }
}

resource "tailscale_acl" "fleet" {
  acl = jsonencode(local.policy)
}

resource "tailscale_tailnet_settings" "fleet" {
  acls_externally_managed_on                  = true
  acls_external_link                          = "https://github.com/markeenmelo/infra/blob/main/opentofu/tailscale/main.tf"
  devices_approval_on                         = true
  devices_auto_updates_on                     = false
  devices_key_duration_days                   = 180
  users_approval_on                           = true
  users_role_allowed_to_join_external_tailnet = "admin"
  route_selection                             = "active-passive-failover"
  posture_identity_collection_on              = false
  depends_on                                  = [tailscale_acl.fleet]
}

resource "tailscale_dns_configuration" "fleet" {
  override_local_dns = true
  nameservers {
    address            = "76.76.2.2"
    use_with_exit_node = false
  }
  nameservers {
    address            = "76.76.10.2"
    use_with_exit_node = false
  }
  split_dns {
    domain = local.domain
    nameservers {
      address            = local.bastion
      use_with_exit_node = true
    }
  }
  dynamic "split_dns" {
    for_each = toset([for name in var.fleet_game_cache.names : trimprefix(name, "*.")])
    content {
      domain = split_dns.value
      nameservers {
        address            = local.bastion
        use_with_exit_node = true
      }
    }
  }
  depends_on = [tailscale_acl.fleet]
}

resource "tailscale_device_tags" "fleet" {
  for_each   = local.tagged
  device_id  = each.value.id
  tags       = each.value.tags
  depends_on = [tailscale_acl.fleet]
  lifecycle {
    prevent_destroy = true
  }
}

resource "tailscale_tailnet_key" "enrollment" {
  for_each            = local.enrollment
  description         = each.key
  tags                = each.value
  preauthorized       = true
  expiry              = 7776000
  recreate_if_invalid = "always"
  depends_on          = [tailscale_acl.fleet, tailscale_tailnet_settings.fleet]
}

output "enrollment_keys" {
  description = "Pre-authorized auth key per host; the operating skill (tailnet.md) says how one reaches secrets/hosts/HOST.yaml."
  value       = { for host, key in tailscale_tailnet_key.enrollment : host => key.key }
  sensitive   = true
}
