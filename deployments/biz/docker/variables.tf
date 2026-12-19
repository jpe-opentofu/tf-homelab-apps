variable "proxmox_kv_mount" {
  description = "OpenBao KV v2 mount holding the Proxmox API credentials."
  type        = string
  validation {
    condition     = trimspace(var.proxmox_kv_mount) != ""
    error_message = "proxmox_kv_mount is required."
  }
}

variable "proxmox_secret_path" {
  description = "OpenBao path of the Proxmox API record: PROXMOX_VE_ENDPOINT, PROXMOX_VE_API_TOKEN and optional PROXMOX_VE_INSECURE."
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
  description = "OpenBao path of the object-storage record: S3_ENDPOINT, S3_REGION, S3_ACCESS_KEY_ID and S3_SECRET_ACCESS_KEY."
  type        = string
  validation {
    condition     = trimspace(var.object_storage_secret_path) != ""
    error_message = "object_storage_secret_path is required."
  }
}

variable "inventory_bucket" {
  description = "Existing private inventory bucket; this workspace never creates or changes its policy."
  type        = string
  validation {
    condition     = trimspace(var.inventory_bucket) != ""
    error_message = "An existing inventory bucket is required."
  }
}

variable "inventory_key" {
  description = "Dedicated object key under apps/biz/docker/; never the monolith inventory key."
  type        = string
  validation {
    condition     = can(regex("^apps/biz/docker/[a-zA-Z0-9_-]+\\.json$", var.inventory_key))
    error_message = "Inventory must use its own apps/biz/docker/<name>.json key."
  }
}

variable "platform_inventory_key" {
  description = "Object key of the platform inventory in inventory_bucket."
  type        = string
  validation {
    condition     = trimspace(var.platform_inventory_key) != ""
    error_message = "A platform inventory object key is required."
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
  description = "Object key of the JSON desired-state object."
  type        = string
  validation {
    condition     = trimspace(var.deployment_key) != ""
    error_message = "A desired-state object key is required."
  }
}

variable "deployment_section" {
  description = "Top-level key of the desired-state object holding this deployment's hosts, optional secret_paths, and optional ingress."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.deployment_section))
    error_message = "The section key must be a lowercase identifier."
  }
}

variable "network_key" {
  description = "Key in the desired-state object's isolated_networks map naming the network, by its vlan tag, that every guest of this deployment joins."
  type        = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9_]*$", var.network_key))
    error_message = "The network key must be a lowercase identifier."
  }
}
