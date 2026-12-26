terraform {
  required_version = ">= 1.11"
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = ">= 0.127.0"
    }
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.75.0"
    }
  }
}
