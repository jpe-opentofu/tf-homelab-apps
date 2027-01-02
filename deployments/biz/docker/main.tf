terraform {
  required_version = ">= 1.11"
  cloud {
    workspaces {}
  }
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "0.127.0"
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
      version = "5.14.0"
    }
  }
}

# Terrakube's workload identity gives each job a short-lived OpenBao token
# through VAULT_* env vars. Provider credentials and endpoints are read from
# OpenBao as ephemeral values, so none is an input, in state, or an output.
provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "proxmox" {
  mount = var.proxmox_kv_mount
  name  = var.proxmox_secret_path

  lifecycle {
    # Credentials are only ever sent to an HTTPS base address.
    postcondition {
      condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", self.data.PROXMOX_VE_ENDPOINT))
      error_message = "The Proxmox API endpoint must be an HTTPS base address without a path, query, or embedded credentials."
    }
  }
}

ephemeral "vault_kv_secret_v2" "object_storage" {
  mount = var.object_storage_kv_mount
  name  = var.object_storage_secret_path

  lifecycle {
    # Credentials are only ever sent to an HTTPS base address.
    postcondition {
      condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", self.data.S3_ENDPOINT))
      error_message = "The object-storage endpoint must be an HTTPS base address without a path, query, or embedded credentials."
    }
  }
}

provider "proxmox" {
  endpoint  = ephemeral.vault_kv_secret_v2.proxmox.data.PROXMOX_VE_ENDPOINT
  api_token = ephemeral.vault_kv_secret_v2.proxmox.data.PROXMOX_VE_API_TOKEN
  insecure  = lower(try(ephemeral.vault_kv_secret_v2.proxmox.data.PROXMOX_VE_INSECURE, "false")) == "true"
}

provider "aws" {
  region                      = ephemeral.vault_kv_secret_v2.object_storage.data.S3_REGION
  access_key                  = ephemeral.vault_kv_secret_v2.object_storage.data.S3_ACCESS_KEY_ID
  secret_key                  = ephemeral.vault_kv_secret_v2.object_storage.data.S3_SECRET_ACCESS_KEY
  s3_use_path_style           = true
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_region_validation      = true
  skip_requesting_account_id  = true
  endpoints {
    s3 = ephemeral.vault_kv_secret_v2.object_storage.data.S3_ENDPOINT
  }
}

# Desired state comes from a private JSON object. The plan fails when the object
# lacks this deployment's section, so a missing or blank object never plans a destroy.
data "aws_s3_object" "deployment" {
  bucket = var.deployment_bucket
  key    = var.deployment_key

  lifecycle {
    postcondition {
      condition = (
        can(jsondecode(self.body)[var.deployment_section].hosts) &&
        try(jsondecode(self.body).isolated_networks[var.network_key].vlan >= 1 && jsondecode(self.body).isolated_networks[var.network_key].vlan <= 4094, false) &&
        can(jsondecode(self.body).domain) && can(jsondecode(self.body).nodes) &&
        can(jsondecode(self.body).apps_catalog.version)
      )
      error_message = "The desired-state object must declare <deployment_section>.hosts, isolated_networks.<network_key>.vlan (1-4094), domain, nodes, and apps_catalog."
    }
  }
}

data "aws_s3_object" "platform_inventory" {
  bucket = var.inventory_bucket
  key    = var.platform_inventory_key

  lifecycle {
    postcondition {
      condition = can(jsondecode(self.body).constants.syslog_port_map.linux) && alltrue([
        for ports in try(values(jsondecode(self.body).constants.syslog_port_map), []) :
        try(ports.standard == floor(ports.standard) && ports.standard >= 1 && ports.standard <= 65535, false)
        ]) && (
        try(
          jsondecode(self.body).constants.service_ports.zot_web == floor(jsondecode(self.body).constants.service_ports.zot_web) &&
          jsondecode(self.body).constants.service_ports.zot_web >= 1 && jsondecode(self.body).constants.service_ports.zot_web <= 65535,
          false
        ) ||
        !anytrue([for guest in values(try(jsondecode(self.body).containers, {})) : contains(guest.tags, "registry")])
      )
      error_message = "The platform inventory must declare a standard syslog port (integer 1-65535) for every family, including linux, and the same kind of port in service_ports.zot_web when a guest has the tag registry."
    }
  }
}

locals {
  deployment         = jsondecode(data.aws_s3_object.deployment.body)
  platform_inventory = jsondecode(data.aws_s3_object.platform_inventory.body)
  section            = local.deployment[var.deployment_section]
  # Every guest of this deployment joins the one isolated network named by network_key.
  apps_hosts = { for name, host in local.section.hosts : name => merge(host, { vlan_id = local.deployment.isolated_networks[var.network_key].vlan }) }
}

module "biz_docker" {
  source = "../../../modules/biz-docker"

  apps_hosts       = local.apps_hosts
  app_secret_paths = lookup(local.section, "secret_paths", {})
  ingress          = lookup(local.section, "ingress", [])
  nodes            = { for name, node in local.deployment.nodes : name => { role = node.role } }
  domain           = local.deployment.domain
  apps_catalog     = local.deployment.apps_catalog
  inventory_bucket = var.inventory_bucket
  inventory_key    = var.inventory_key
  syslog_port_map  = { for family, ports in local.platform_inventory.constants.syslog_port_map : family => { standard = ports.standard } }
  registry_urls = [
    for guest in values(try(local.platform_inventory.containers, {})) :
    "http://${guest.fqdn}:${local.platform_inventory.constants.service_ports.zot_web}" if contains(guest.tags, "registry")
  ]
}

output "ansible_inventory" {
  description = "Scoped private inventory, without provider credentials or application secrets."
  value       = module.biz_docker.ansible_inventory
  sensitive   = true
}
