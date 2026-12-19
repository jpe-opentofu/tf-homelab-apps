variable "proxmox_endpoint" {
  description = "Private HTTPS API endpoint. Credentials arrive through PROXMOX_VE_* environment variables."
  type        = string
  validation {
    condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", var.proxmox_endpoint))
    error_message = "The API endpoint must be an HTTPS base address without a path, query, or embedded credentials."
  }
}

variable "inventory_endpoint" {
  description = "Private S3-compatible HTTPS endpoint. Credentials arrive through the AWS environment chain."
  type        = string
  validation {
    condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", var.inventory_endpoint))
    error_message = "The inventory endpoint must be an HTTPS base address without a path, query, or embedded credentials."
  }
}

variable "inventory_region" {
  description = "Signing region of the existing S3-compatible inventory service."
  type        = string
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

variable "apps_catalog" {
  description = "Private version 1 apps contract from its protected runtime source; modules/biz-docker enforces its type and rules."
  type        = any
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
