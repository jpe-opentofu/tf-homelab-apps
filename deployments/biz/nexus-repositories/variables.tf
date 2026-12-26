variable "nexus_kv_mount" {
  description = "OpenBao KV v2 mount holding the Nexus server URL and admin credential."
  type        = string
  validation {
    condition     = trimspace(var.nexus_kv_mount) != ""
    error_message = "nexus_kv_mount is required."
  }
}

variable "nexus_secret_path" {
  description = "OpenBao path of the record containing NXRM_SERVER_URL, NXRM_SERVER_USERNAME, and NXRM_SERVER_PASSWORD."
  type        = string
  validation {
    condition     = trimspace(var.nexus_secret_path) != ""
    error_message = "nexus_secret_path is required."
  }
}
