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
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

provider "vault" {
  skip_child_token = true
}

ephemeral "vault_kv_secret_v2" "proxmox" {
  mount = var.proxmox_kv_mount
  name  = var.proxmox_secret_path

  lifecycle {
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

data "aws_s3_object" "deployment" {
  bucket = var.deployment_bucket
  key    = var.deployment_key

  lifecycle {
    postcondition {
      condition = (
        can(jsondecode(self.body)[var.deployment_section].hosts.nexus) &&
        try(length(jsondecode(self.body)[var.deployment_section].hosts) == 1, false) &&
        try(jsondecode(self.body).isolated_networks[var.network_key].vlan >= 1 && jsondecode(self.body).isolated_networks[var.network_key].vlan <= 4094, false) &&
        can(jsondecode(self.body).domain) && can(jsondecode(self.body).nodes)
      )
      error_message = "The desired-state object must provide one Nexus host, its network VLAN, the DNS domain, and parent-node metadata."
    }
  }
}

locals {
  deployment = jsondecode(data.aws_s3_object.deployment.body)
  section    = local.deployment[var.deployment_section]
  guests = { for name, host in local.section.hosts : name => merge(host, {
    vlan_id           = local.deployment.isolated_networks[var.network_key].vlan
    data_datastore_id = host.blob_store_datastore_id
  }) }
}

module "biz_guests" {
  source = "../../../modules/biz-guests"

  guests           = local.guests
  ingress          = lookup(local.section, "ingress", [])
  nodes            = { for name, node in local.deployment.nodes : name => { role = node.role } }
  domain           = local.deployment.domain
  inventory_bucket = var.inventory_bucket
  inventory_key    = var.inventory_key
}

output "ansible_inventory" {
  description = "Scoped private Nexus guest inventory, without provider credentials or application secrets."
  value       = module.biz_guests.ansible_inventory
  sensitive   = true
}

moved {
  from = module.biz_nexus
  to   = module.biz_guests
}
