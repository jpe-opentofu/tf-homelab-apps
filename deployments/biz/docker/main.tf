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

# Desired state comes from a private JSON object. The plan fails when the object
# lacks this deployment's section, so a missing or blank object never plans a destroy.
data "aws_s3_object" "deployment" {
  bucket = var.deployment_bucket
  key    = var.deployment_key

  lifecycle {
    postcondition {
      condition     = can(jsondecode(self.body)[var.deployment_section].hosts) && try(jsondecode(self.body).isolated_networks[var.network_key].vlan >= 1 && jsondecode(self.body).isolated_networks[var.network_key].vlan <= 4094, false) && can(jsondecode(self.body).domain) && can(jsondecode(self.body).nodes) && can(jsondecode(self.body).apps_catalog.version)
      error_message = "The desired-state object must declare <deployment_section>.hosts, isolated_networks.<network_key>.vlan (1-4094), domain, nodes, and apps_catalog."
    }
  }
}

locals {
  deployment = jsondecode(data.aws_s3_object.deployment.body)
  section    = local.deployment[var.deployment_section]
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
}

output "ansible_inventory" {
  description = "Scoped private inventory, without provider credentials or application secrets."
  value       = module.biz_docker.ansible_inventory
  sensitive   = true
}
