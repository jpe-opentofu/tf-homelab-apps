terraform {
  required_version = ">= 1.11"
  cloud {
    workspaces {}
  }
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.125.2"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "6.75.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.9.1"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.13.0"
    }
  }
}

# Terrakube injects short-lived provider credentials through the environment.
# No credential is an input, resource attribute, inventory field, or output.
provider "proxmox" {
  endpoint = var.proxmox_endpoint
  insecure = false
}

provider "aws" {
  region                      = var.inventory_region
  s3_use_path_style           = true
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
  skip_requesting_account_id  = true
  endpoints {
    s3 = var.inventory_endpoint
  }
}

# Terrakube supplies OpenBao-compatible Vault credentials through VAULT_* env vars.
provider "vault" {}

resource "proxmox_virtual_environment_container" "apps" {
  for_each = var.apps_hosts

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  tags          = sort(distinct(concat(["apps", "docker"], each.value.tags)))
  unprivileged  = true
  protection    = false
  started       = true
  start_on_boot = true

  cpu {
    cores = each.value.cpu_cores
  }
  memory {
    dedicated = each.value.memory_mb
    swap      = each.value.swap_mb
  }
  disk {
    datastore_id = each.value.datastore_id
    size         = each.value.disk_gb
  }
  operating_system {
    template_file_id = each.value.template_file_id
    type             = "debian"
  }
  features {
    nesting = true
    keyctl  = true
    fuse    = true
  }
  initialization {
    hostname = local.guest_names[each.key]
    dns {
      domain = var.domain
    }
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
  }
  network_interface {
    name        = "eth0"
    bridge      = each.value.bridge
    vlan_id     = each.value.vlan_id
    mac_address = each.value.mac_address
    firewall    = true
  }

  dynamic "mount_point" {
    for_each = local.app_mount_points[each.key]
    content {
      volume = mount_point.value.volume
      path   = mount_point.value.path
      backup = mount_point.value.backup
    }
  }
  lifecycle {
    precondition {
      condition     = contains(keys(var.nodes), each.value.node_name)
      error_message = "Every managed guest must reference a supplied inventory node."
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "apps" {
  for_each = var.apps_hosts

  node_name     = each.value.node_name
  container_id  = proxmox_virtual_environment_container.apps[each.key].vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  output_policy = "ACCEPT"
}

resource "proxmox_virtual_environment_firewall_rules" "apps" {
  for_each = var.apps_hosts

  node_name    = each.value.node_name
  container_id = proxmox_virtual_environment_container.apps[each.key].vm_id

  dynamic "rule" {
    for_each = concat(each.value.ingress_rules, flatten([
      for route in var.ingress : [for source in route.source_cidrs : {
        protocol    = "tcp"
        port        = route.port
        source_cidr = source
      }] if route.host == each.key
    ]))
    content {
      type    = "in"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      source  = rule.value.source_cidr
      comment = "Declared application access"
    }
  }
  depends_on = [proxmox_virtual_environment_firewall_options.apps]
}
