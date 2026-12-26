terraform {
  required_version = ">= 1.11"
  cloud {
    workspaces {}
  }
  required_providers {
    sonatyperepo = {
      source  = "sonatype-nexus-community/sonatyperepo"
      version = "1.24.0"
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

ephemeral "vault_kv_secret_v2" "nexus" {
  mount = var.nexus_kv_mount
  name  = var.nexus_secret_path

  lifecycle {
    postcondition {
      condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", self.data.NXRM_SERVER_URL))
      error_message = "The Nexus server URL must be an HTTPS base address without a path, query, or embedded credentials."
    }
  }
}

provider "sonatyperepo" {
  url      = ephemeral.vault_kv_secret_v2.nexus.data.NXRM_SERVER_URL
  username = ephemeral.vault_kv_secret_v2.nexus.data.NXRM_SERVER_USERNAME
  password = ephemeral.vault_kv_secret_v2.nexus.data.NXRM_SERVER_PASSWORD
}

locals {
  repository_storage = {
    blob_store_name                = "default"
    strict_content_type_validation = true
  }
  proxy_cache = {
    content_max_age  = -1
    metadata_max_age = 60
  }
  negative_cache = {
    enabled      = true
    time_to_live = 5
  }
  http_client = {
    blocked    = false
    auto_block = true
  }
}

resource "sonatyperepo_repository_ansiblegalaxy_proxy" "ansible_galaxy" {
  name           = "ansible-galaxy-proxy"
  online         = true
  storage        = local.repository_storage
  negative_cache = local.negative_cache
  http_client    = local.http_client

  proxy = merge(local.proxy_cache, {
    remote_url = "https://galaxy.ansible.com"
  })
}

resource "sonatyperepo_repository_terraform_proxy" "opentofu_registry" {
  name           = "opentofu-registry-proxy"
  online         = true
  storage        = local.repository_storage
  negative_cache = local.negative_cache
  http_client    = local.http_client
  terraform      = {}

  proxy = merge(local.proxy_cache, {
    remote_url = "https://registry.opentofu.org"
  })
}
