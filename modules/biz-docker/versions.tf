terraform {
  required_version = ">= 1.11"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.125.2"
    }
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.9.1"
    }
    vault = {
      source  = "hashicorp/vault"
      version = ">= 5.13.0"
    }
  }
}
