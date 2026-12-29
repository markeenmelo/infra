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

variable "fleet" {
  description = "Fleet facts from modules/opentofu.nix; the tofu app sets it."
  type = object({
    domain     = string
    hosts      = map(string)
    pinned     = map(list(string))
    operators  = list(string)
    telemetry  = map(object({ metrics = number, logs = number }))
    routes     = map(string)
    lan        = map(object({ gateway = string }))
    resolvers  = list(string)
    game_cache = object({ address = string, names = list(string) })
    ports = object({
      nix_cache   = number
      garage      = number
      public      = number
      bans        = number
      orca        = number
      paseo       = number
      rex         = number
      state       = number
      voice       = number
      forgejo_ssh = number
      livekit     = number
      minecraft   = list(number)
      phone_link  = object({ from = number, to = number })
    })
  })
}

locals {
  domain    = var.fleet.domain
  bastion   = var.fleet.hosts.bastion
  telemetry = { for host, ports in var.fleet.telemetry : host => values(ports) if ports != null }
  hosts = merge({
    grafite = var.fleet.pinned.grafite[0]
  }, var.fleet.hosts)
  admin_clients = concat(var.fleet.operators, ["grafite"])
  nix_cache     = ["bastion:${var.fleet.ports.nix_cache}", "bastion:${var.fleet.ports.garage}"]
  rex           = [for dst in ["bastion", "tag:admin-client", "tag:kid", "tag:satellite", "tag:agent"] : "${dst}:${var.fleet.ports.rex}"]
  no_rex        = concat(local.rex, ["edge:${var.fleet.ports.rex}"])
  minecraft     = [for port in var.fleet.ports.minecraft : "bastion:${port}"]
  operators     = var.fleet.operators
  phone_link    = ["tcp:${var.fleet.ports.phone_link.from}-${var.fleet.ports.phone_link.to}", "udp:${var.fleet.ports.phone_link.from}"]
  enrollment = merge({ for host in var.fleet.operators : host => ["tag:admin-client"] }, {
    edge     = ["tag:server"]
    bastion  = ["tag:server", "tag:bastion"]
    ca       = ["tag:vpn-exit"]
    us       = ["tag:vpn-exit"]
    br       = ["tag:vpn-exit"]
    agents   = ["tag:agent"]
    hermes   = ["tag:hermes"]
    inspiron = ["tag:kid"]
    surface  = ["tag:satellite"]
  })
  tagged = {
    bastion = { id = "nRazrRf2yE11CNTRL", tags = ["tag:server", "tag:bastion"] }
    grafite = { id = "n1TZtEdZaA11CNTRL", tags = ["tag:admin-client"] }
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
      "tag:agent"             = ["tag:infra-provisioner"]
      "tag:hermes"            = ["tag:infra-provisioner"]
      "tag:kid"               = ["tag:infra-provisioner"]
      "tag:satellite"         = ["tag:infra-provisioner"]
    }
    groups = { "group:members" = ["naralidy.anjos@gmail.com", "markeenmelo@github"] }
    hosts  = local.hosts
    autoApprovers = {
      exitNode = ["tag:vpn-exit"]
      routes   = { for lan in values(var.fleet.routes) : lan => ["tag:bastion"] }
    }
    grants = concat([for host, ports in local.telemetry : { src = [host], dst = ["bastion"], ip = [for port in ports : "tcp:${port}"] }], [
      { src = ["tag:admin-client"], dst = ["tag:server", "tag:admin-client", "tag:agent", "tag:hermes", "tag:kid", "tag:satellite"], ip = ["tcp:22"] },
      { src = ["tag:admin-client"], dst = ["tag:agent"], ip = ["tcp:${var.fleet.ports.paseo}", "tcp:${var.fleet.ports.orca}"] },
      { src = ["markeenmelo@github"], dst = ["bastion", "tag:admin-client", "tag:kid", "tag:satellite", "tag:agent"], ip = ["tcp:${var.fleet.ports.rex}"] },
      { src = ["tag:agent"], dst = ["bastion"], ip = ["tcp:443"] },
      { src = ["tag:hermes"], dst = ["bastion"], ip = ["tcp:443"] },
      { src = ["tag:satellite"], dst = ["bastion"], ip = ["tcp:443"] },
      { src = ["edge"], dst = ["bastion"], ip = ["tcp:${var.fleet.ports.public}", "tcp:${var.fleet.ports.bans}"] },
      { src = ["bastion"], dst = ["edge"], ip = ["tcp:${var.fleet.ports.livekit}"] },
      { src = ["bastion"], dst = ["tag:satellite"], ip = ["tcp:${var.fleet.ports.voice}"] },
      { src = local.operators, dst = ["bastion"], ip = ["tcp:${var.fleet.ports.state}"] },
      { src = local.admin_clients, dst = ["bastion"], ip = ["tcp:${var.fleet.ports.forgejo_ssh}"] },
      { src = ["grafite"], dst = local.operators, ip = local.phone_link },
      { src = local.operators, dst = ["grafite"], ip = local.phone_link },
      { src = concat(local.admin_clients, ["tag:kid", "tag:satellite"]), dst = ["bastion"], ip = ["tcp:${var.fleet.ports.nix_cache}", "tcp:${var.fleet.ports.garage}"] },
      { src = concat(local.operators, ["tag:kid"]), dst = ["bastion"], ip = [for port in var.fleet.ports.minecraft : "tcp:${port}"] },
      { src = concat(local.admin_clients, ["group:members"]), dst = ["bastion"], ip = ["tcp:443", "udp:443"] },
      { src = local.admin_clients, dst = [var.fleet.lan.bastion.gateway], ip = ["tcp:443"] },
      { src = local.admin_clients, dst = [var.fleet.routes.iot, var.fleet.routes.kids], ip = ["*"] },
      { src = concat(local.admin_clients, ["group:members"]), dst = ["${var.fleet.game_cache.address}/32"], ip = ["tcp:80", "tcp:443"] },
      { src = ["tag:admin-client", "group:members"], dst = ["bastion"], ip = ["tcp:53", "udp:53"] },
      { src = ["tag:admin-client", "group:members"], dst = ["autogroup:internet"], ip = ["*"] },
    ])
    tests = concat([for tag in ["tag:kid", "tag:satellite"] : { src = tag, proto = "tcp", accept = concat(local.nix_cache, tag == "tag:satellite" ? ["bastion:443"] : local.minecraft), deny = concat(local.no_rex, tag == "tag:satellite" ? local.minecraft : ["bastion:443"], ["edge:${var.fleet.ports.livekit}", "bastion:${var.fleet.ports.forgejo_ssh}", "bastion:22", "bastion:${var.fleet.ports.public}", "bastion:${var.fleet.ports.bans}", "edge:22", "tag:admin-client:22", "tag:kid:22", "tag:satellite:22", "tag:agent:22", "tag:hermes:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "bastion:53", "bastion:${var.fleet.ports.state}"], [for port in setsubtract(flatten(values(local.telemetry)), flatten([for host, tags in local.enrollment : lookup(local.telemetry, host, []) if contains(tags, tag)])) : "bastion:${port}"]) }], [for host, ports in local.telemetry : { src = host, proto = "tcp", accept = [for port in ports : "bastion:${port}"], deny = [for port in setsubtract(flatten(values(local.telemetry)), ports) : "bastion:${port}"] }], [
      { src = "tag:admin-client", proto = "tcp", accept = ["tag:server:22", "tag:agent:22", "tag:hermes:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "tag:kid:22", "tag:satellite:22"], deny = local.no_rex },
      { src = "thinkpad", proto = "tcp", accept = concat(local.nix_cache, local.minecraft, ["bastion:${var.fleet.ports.state}", "bastion:${var.fleet.ports.forgejo_ssh}", "${var.fleet.game_cache.address}:80", "${var.fleet.game_cache.address}:443"]) },
      { src = "tag:server", proto = "tcp", deny = concat(local.no_rex, ["tag:server:22", "tag:agent:22", "tag:hermes:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "tag:admin-client:22", "tag:kid:22", "tag:satellite:22"]) },
      { src = "group:members", proto = "tcp", accept = ["${var.fleet.game_cache.address}:80", "${var.fleet.game_cache.address}:443"], deny = ["edge:${var.fleet.ports.livekit}", "bastion:${var.fleet.ports.forgejo_ssh}", "tag:server:22", "tag:admin-client:22", "tag:agent:22", "tag:hermes:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "bastion:${var.fleet.ports.state}", "tag:kid:22", "tag:satellite:22"] },
      { src = "tag:vpn-exit", proto = "tcp", deny = ["tag:server:22", "tag:admin-client:22", "tag:agent:22", "tag:hermes:22", "tag:kid:22", "tag:satellite:22", "bastion:443", "bastion:${var.fleet.ports.state}"] },
      { src = "tag:agent", proto = "tcp", accept = ["bastion:443"], deny = concat(local.no_rex, ["edge:${var.fleet.ports.livekit}", "bastion:${var.fleet.ports.forgejo_ssh}", "tag:server:22", "tag:admin-client:22", "tag:kid:22", "tag:satellite:22", "tag:hermes:22", "bastion:${var.fleet.ports.public}", "bastion:${var.fleet.ports.bans}", "bastion:53", "bastion:${var.fleet.ports.state}"]) },
      { src = "bastion", proto = "tcp", accept = ["edge:${var.fleet.ports.livekit}", "tag:satellite:${var.fleet.ports.voice}"] },
      { src = "edge", proto = "tcp", accept = ["bastion:${var.fleet.ports.public}", "bastion:${var.fleet.ports.bans}"], deny = concat(local.no_rex, ["edge:${var.fleet.ports.livekit}", "bastion:${var.fleet.ports.forgejo_ssh}", "bastion:443", "bastion:53", "bastion:${var.fleet.ports.state}"], [for route in values(var.fleet.routes) : "${cidrhost(route, 1)}:443"], ["${var.fleet.game_cache.address}:80", "${var.fleet.game_cache.address}:443"]) },
      { src = "markeenmelo@github", proto = "tcp", accept = local.rex, deny = ["edge:${var.fleet.ports.rex}", "tag:server:22", "tag:admin-client:22", "tag:kid:22", "tag:satellite:22", "tag:agent:22", "tag:hermes:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "bastion:${var.fleet.ports.forgejo_ssh}", "bastion:${var.fleet.ports.state}"] },
      { src = "naralidy.anjos@gmail.com", proto = "tcp", deny = local.no_rex },
      { src = "beast", proto = "tcp", accept = concat(local.nix_cache, local.minecraft) },
      { src = "tag:agent", proto = "tcp", deny = local.nix_cache },
      { src = "tag:hermes", proto = "tcp", accept = ["bastion:443"], deny = concat(local.nix_cache, local.no_rex, ["edge:${var.fleet.ports.livekit}", "bastion:${var.fleet.ports.forgejo_ssh}", "bastion:${var.fleet.ports.public}", "bastion:${var.fleet.ports.bans}", "bastion:22", "bastion:53", "bastion:${var.fleet.ports.state}", "tag:server:22", "tag:admin-client:22", "tag:agent:22", "tag:agent:${var.fleet.ports.paseo}", "tag:agent:${var.fleet.ports.orca}", "tag:kid:22", "tag:satellite:22"]) },
      { src = "edge", proto = "tcp", deny = local.nix_cache },
      ], [for proto in ["tcp", "udp"] : { src = "grafite", proto = proto, accept = [for host in local.operators : "${host}:${var.fleet.ports.phone_link.from}"] }
      ], flatten([for proto in ["tcp", "udp"] : [for host in local.operators : { src = host, proto = proto, accept = ["grafite:${var.fleet.ports.phone_link.from}"], deny = [for other in local.operators : "${other}:${var.fleet.ports.phone_link.from}" if other != host] }]]), flatten([for proto in ["tcp", "udp"] : [for src in ["tag:server", "tag:vpn-exit", "tag:kid", "tag:satellite", "tag:agent", "tag:hermes", "group:members"] : { src = src, proto = proto, deny = [for host in concat(local.operators, ["grafite"]) : "${host}:${var.fleet.ports.phone_link.from}"] }]]), [for src in ["edge", "grafite", "tag:agent", "tag:hermes", "group:members"] : { src = src, proto = "tcp", deny = local.minecraft }
      ], [for src in ["edge", "tag:admin-client", "tag:kid", "tag:agent", "tag:hermes", "group:members"] : { src = src, proto = "tcp", deny = ["tag:satellite:${var.fleet.ports.voice}"] }
    ])
  }
}

resource "tailscale_acl" "fleet" {
  acl = jsonencode(local.policy)
}

# shortcut: HTTPS certificates are switched on in the admin console, since an OAuth client can neither read nor write httpsEnabled (terraform-provider-tailscale#831); declare https_enabled = true once the API allows it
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
  dynamic "nameservers" {
    for_each = var.fleet.resolvers
    content {
      address            = nameservers.value
      use_with_exit_node = false
    }
  }
  split_dns {
    domain = local.domain
    nameservers {
      address            = local.bastion
      use_with_exit_node = true
    }
  }
  dynamic "split_dns" {
    for_each = toset([for name in var.fleet.game_cache.names : trimprefix(name, "*.")])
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

data "tailscale_devices" "pinned" {
  for_each    = var.fleet.pinned
  name_prefix = each.key
  lifecycle {
    postcondition {
      condition     = length([for device in self.devices : device if device.hostname == each.key]) <= 1
      error_message = "${length([for device in self.devices : device if device.hostname == each.key])} tailnet devices are named ${each.key}: delete the stale ones, since the drift check below can only compare one."
    }
    postcondition {
      condition     = length([for device in self.devices : device if device.hostname == each.key]) == 0 || toset(flatten([for device in self.devices : device.addresses if device.hostname == each.key])) == toset(each.value)
      error_message = "${each.key} holds ${join(" ", flatten([for device in self.devices : device.addresses if device.hostname == each.key]))} on the tailnet, but the fleet pins ${join(" ", each.value)} in bastion's LAN proxy rules: update its addresses (a guest's tailnetAddresses, a host's tailnetAddress and tailnetAddress6, the phone's fleet.phoneAddresses), or those rules miss it."
    }
  }
}

check "pinned_enrolled" {
  assert {
    condition     = alltrue([for name, lookup in data.tailscale_devices.pinned : anytrue([for device in lookup.devices : device.hostname == name])])
    error_message = "A guest or host whose addresses the fleet pins has no tailnet node, so its address drift goes unchecked: re-enroll a guest with this project's key, or restore a host's carried tailnet identity."
  }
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
