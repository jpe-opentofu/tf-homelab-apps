variable "nexus_kv_mount" {
  description = "OpenBao KV v2 mount holding the Nexus admin password."
  type        = string
  validation {
    condition     = trimspace(var.nexus_kv_mount) != ""
    error_message = "nexus_kv_mount is required."
  }
}

variable "nexus_secret_path" {
  description = "OpenBao path of the record whose admin_password field the guest's role seeds."
  type        = string
  validation {
    condition     = trimspace(var.nexus_secret_path) != ""
    error_message = "nexus_secret_path is required."
  }
}

variable "nexus_server_url" {
  description = "HTTPS base address of the Nexus server."
  type        = string
  validation {
    condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", var.nexus_server_url))
    error_message = "The Nexus server URL must be an HTTPS base address without a path, query, or embedded credentials."
  }
}
