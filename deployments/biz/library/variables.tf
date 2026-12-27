variable "proxmox_kv_mount" {
  description = "OpenBao KV v2 mount holding the Proxmox API credentials."
  type        = string
  validation {
    condition     = trimspace(var.proxmox_kv_mount) != ""
    error_message = "proxmox_kv_mount is required."
  }
}

variable "proxmox_secret_path" {
  description = "OpenBao path of the Proxmox API record."
  type        = string
  validation {
    condition     = trimspace(var.proxmox_secret_path) != ""
    error_message = "proxmox_secret_path is required."
  }
}

variable "object_storage_kv_mount" {
  description = "OpenBao KV v2 mount holding the S3-compatible object-storage credentials."
  type        = string
  validation {
    condition     = trimspace(var.object_storage_kv_mount) != ""
    error_message = "object_storage_kv_mount is required."
  }
}

variable "object_storage_secret_path" {
  description = "OpenBao path of the S3-compatible object-storage record."
  type        = string
  validation {
    condition     = trimspace(var.object_storage_secret_path) != ""
    error_message = "object_storage_secret_path is required."
  }
}

variable "inventory_bucket" {
  description = "Existing private inventory bucket."
  type        = string
  validation {
    condition     = trimspace(var.inventory_bucket) != ""
    error_message = "An existing inventory bucket is required."
  }
}

variable "inventory_key" {
  description = "Dedicated private inventory object key for these guests."
  type        = string
  validation {
    condition     = can(regex("^apps/biz/library/[a-zA-Z0-9_-]+\\.json$", var.inventory_key))
    error_message = "Inventory must use its own apps/biz/library/<name>.json key."
  }
}

variable "deployment_bucket" {
  description = "Existing private bucket holding the desired-state object."
  type        = string
  validation {
    condition     = trimspace(var.deployment_bucket) != ""
    error_message = "A desired-state bucket is required."
  }
}

variable "deployment_key" {
  description = "Object key of the private desired-state JSON object."
  type        = string
  validation {
    condition     = trimspace(var.deployment_key) != ""
    error_message = "A desired-state object key is required."
  }
}

variable "deployment_section" {
  description = "Top-level desired-state object key holding hosts for this deployment."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.deployment_section))
    error_message = "The deployment section must be a lowercase identifier."
  }
}

variable "network_key" {
  description = "Key in the desired-state isolated_networks map naming the network for these guests."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.network_key))
    error_message = "The network key must be a lowercase identifier."
  }
}
