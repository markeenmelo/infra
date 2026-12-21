terraform {
  required_version = ">= 1.10"
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 10.0.0"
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

variable "tenancy_ocid" {
  description = "OCID of the tenancy, whose root compartment holds every resource."
  type        = string
}

variable "user_ocid" {
  description = "OCID of the user the API signing key belongs to."
  type        = string
}

variable "fingerprint" {
  description = "Fingerprint of the API signing key."
  type        = string
}

variable "private_key" {
  description = "The API signing key, PEM."
  type        = string
  sensitive   = true
}

variable "region" {
  description = "The tenancy's home region, the only one where Always Free resources exist."
  type        = string
}

variable "fleet" {
  description = "Fleet facts from modules/opentofu.nix; the tofu app sets it."
  type = object({
    deploy_keys  = string
    unlock_ports = list(number)
    ports        = object({ tailscale = number, livekit_tcp = number, livekit_udp = object({ from = number, to = number }) })
  })
}

variable "alert_email" {
  description = "Address that hears of any spend in the tenancy."
  type        = string
  sensitive   = true
}

variable "install" {
  description = "The instance an install is under way on, empty otherwise: the border then admits SSH on port 22, where the stock image and the nixos-anywhere installer listen, and that instance alone gets at least the memory the installer has been through an install at."
  type        = string
  default     = ""
  validation {
    condition     = var.install == "" || contains(keys(local.instances), var.install)
    error_message = "install names an instance in local.instances, or is empty."
  }
}

provider "oci" {
  tenancy_ocid = var.tenancy_ocid
  user_ocid    = var.user_ocid
  fingerprint  = var.fingerprint
  private_key  = var.private_key
  region       = var.region
}

locals {
  instances = {
    edge = { ocpus = 1, memory = 6 }
  }
  free             = { ocpus = 2, memory = 12, micros = 2, storage = 200, backups = 5 }
  home             = "in tenancy where request.region = '${var.region}'"
  shape            = "VM.Standard.A1.Flex"
  boot_volume      = 50
  backup_weeks     = 3
  installer_memory = 6
  memory           = { for name, instance in local.instances : name => name == var.install ? max(instance.memory, local.installer_memory) : instance.memory }
  network          = "10.80.0.0/24"
  anywhere         = "0.0.0.0/0"
  tcp_ports        = concat([80, 443, var.fleet.ports.livekit_tcp], var.fleet.unlock_ports, var.install == "" ? [] : [22])
  protocol         = { tcp = "6", udp = "17" }
}

data "oci_identity_availability_domains" "home" {
  compartment_id = var.tenancy_ocid
}

data "oci_core_images" "installer" {
  compartment_id           = var.tenancy_ocid
  operating_system         = "Canonical Ubuntu"
  operating_system_version = "24.04"
  shape                    = local.shape
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

resource "oci_core_vcn" "fleet" {
  compartment_id = var.tenancy_ocid
  display_name   = "fleet"
  cidr_blocks    = [local.network]
}

resource "oci_core_internet_gateway" "fleet" {
  compartment_id = var.tenancy_ocid
  vcn_id         = oci_core_vcn.fleet.id
  display_name   = "fleet"
}

resource "oci_core_default_route_table" "fleet" {
  manage_default_resource_id = oci_core_vcn.fleet.default_route_table_id
  route_rules {
    destination       = local.anywhere
    network_entity_id = oci_core_internet_gateway.fleet.id
  }
}

# shortcut: one security list admits the edge's ports to every instance in the subnet, move them to a network security group per instance when a second instance must not get them
resource "oci_core_default_security_list" "fleet" {
  manage_default_resource_id = oci_core_vcn.fleet.default_security_list_id
  egress_security_rules {
    destination = local.anywhere
    protocol    = "all"
  }
  dynamic "ingress_security_rules" {
    for_each = local.tcp_ports
    content {
      source   = local.anywhere
      protocol = local.protocol.tcp
      tcp_options {
        min = ingress_security_rules.value
        max = ingress_security_rules.value
      }
    }
  }
  ingress_security_rules {
    source   = local.anywhere
    protocol = local.protocol.udp
    udp_options {
      min = var.fleet.ports.tailscale
      max = var.fleet.ports.tailscale
    }
  }
  ingress_security_rules {
    source   = local.anywhere
    protocol = local.protocol.udp
    udp_options {
      min = var.fleet.ports.livekit_udp.from
      max = var.fleet.ports.livekit_udp.to
    }
  }
}

resource "oci_core_subnet" "fleet" {
  compartment_id = var.tenancy_ocid
  vcn_id         = oci_core_vcn.fleet.id
  display_name   = "fleet"
  cidr_block     = local.network
}

resource "oci_core_instance" "fleet" {
  for_each            = local.instances
  compartment_id      = var.tenancy_ocid
  availability_domain = data.oci_identity_availability_domains.home.availability_domains[0].name
  display_name        = each.key
  shape               = local.shape
  shape_config {
    ocpus         = each.value.ocpus
    memory_in_gbs = local.memory[each.key]
  }
  source_details {
    source_type             = "image"
    source_id               = data.oci_core_images.installer.images[0].id
    boot_volume_size_in_gbs = local.boot_volume
  }
  create_vnic_details {
    subnet_id        = oci_core_subnet.fleet.id
    assign_public_ip = false
  }
  metadata = {
    ssh_authorized_keys = var.fleet.deploy_keys
  }
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [source_details[0].source_id, metadata]
    precondition {
      condition     = sum(values(local.memory)) <= local.free.memory && sum([for instance in values(local.instances) : instance.ocpus]) <= local.free.ocpus && length(local.instances) * local.boot_volume <= local.free.storage
      error_message = "The instances, with the one being installed at the installer's memory, exceed the free A1 allowance or the free block storage in local.free."
    }
  }
}

data "oci_core_private_ips" "fleet" {
  for_each   = local.instances
  subnet_id  = oci_core_subnet.fleet.id
  ip_address = oci_core_instance.fleet[each.key].private_ip
}

resource "oci_core_public_ip" "fleet" {
  for_each       = data.oci_core_private_ips.fleet
  compartment_id = var.tenancy_ocid
  display_name   = each.key
  lifetime       = "RESERVED"
  private_ip_id  = each.value.private_ips[0].id
  lifecycle {
    prevent_destroy = true
  }
}

resource "oci_core_volume_backup_policy" "weekly" {
  compartment_id = var.tenancy_ocid
  display_name   = "weekly"
  schedules {
    backup_type       = "INCREMENTAL"
    period            = "ONE_WEEK"
    retention_seconds = local.backup_weeks * 7 * 24 * 60 * 60
    time_zone         = "UTC"
  }
  lifecycle {
    precondition {
      condition     = length(local.instances) * (local.backup_weeks + 1) <= local.free.backups
      error_message = "The weekly boot volume backups, with the one being written while the oldest still stands, exceed the free backups in local.free."
    }
  }
}

resource "oci_core_volume_backup_policy_assignment" "boot" {
  for_each  = oci_core_instance.fleet
  asset_id  = each.value.boot_volume_id
  policy_id = oci_core_volume_backup_policy.weekly.id
}

resource "oci_limits_quota" "free" {
  compartment_id = var.tenancy_ocid
  name           = "free"
  description    = "Refuses compute and block storage beyond the Always Free allowance."
  statements = [
    "zero compute-core quotas in tenancy",
    "set compute-core quota standard-a1-core-count to ${local.free.ocpus} ${local.home}",
    "set compute-core quota standard-a1-core-regional-count to ${local.free.ocpus} ${local.home}",
    "set compute-core quota standard-e2-micro-core-count to ${local.free.micros} ${local.home}",
    "zero compute-memory quotas in tenancy",
    "set compute-memory quota standard-a1-memory-count to ${local.free.memory} ${local.home}",
    "set compute-memory quota standard-a1-memory-regional-count to ${local.free.memory} ${local.home}",
    "zero block-storage quota total-storage-gb in tenancy",
    "set block-storage quota total-storage-gb to ${local.free.storage} ${local.home}",
    "zero block-storage quota backup-count in tenancy",
    "set block-storage quota backup-count to ${local.free.backups} ${local.home}",
  ]
}

resource "oci_budget_budget" "spend" {
  compartment_id = var.tenancy_ocid
  display_name   = "spend"
  description    = "Any spend at all: the tenancy is meant to cost nothing."
  amount         = 1
  reset_period   = "MONTHLY"
  target_type    = "COMPARTMENT"
  targets        = [var.tenancy_ocid]
}

resource "oci_budget_alert_rule" "spend" {
  budget_id      = oci_budget_budget.spend.id
  display_name   = "spend"
  type           = "ACTUAL"
  threshold_type = "ABSOLUTE"
  threshold      = 0.01
  recipients     = var.alert_email
}

output "addresses" {
  description = "Each instance's reserved public IPv4 address, which goes in fleet.hosts.HOST.publicAddress."
  value       = { for name, address in oci_core_public_ip.fleet : name => address.ip_address }
}
