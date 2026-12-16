variable "proxmox_endpoint" {
  description = "Private HTTPS API endpoint. Credentials arrive through PROXMOX_VE_* environment variables."
  type        = string
  validation {
    condition     = can(regex("^https://[a-zA-Z0-9.-]+(:[0-9]+)?/?$", var.proxmox_endpoint))
    error_message = "The API endpoint must be an HTTPS base address without a path, query, or embedded credentials."
  }
}

variable "apps_hosts" {
  description = "Sole explicit private assignment of apps guests owned by this workspace, keyed by app name. Existing node, bridge, datastore, and template references only. No credentials or monolith resource discovery."
  type = map(object({
    vm_id            = number
    node_name        = string
    template_file_id = string
    datastore_id     = string
    bridge           = string
    vlan_id          = optional(number)
    mac_address      = string
    tags             = list(string)
    cpu_cores        = number
    memory_mb        = number
    swap_mb          = number
    disk_gb          = number
    ingress_rules = optional(list(object({
      protocol    = string
      port        = number
      source_cidr = string
    })), [])
  }))
  validation {
    condition = alltrue([
      for name, h in var.apps_hosts : h.vm_id >= 100 && floor(h.vm_id) == h.vm_id &&
      h.cpu_cores >= 1 && floor(h.cpu_cores) == h.cpu_cores && h.memory_mb >= 512 &&
      h.swap_mb >= 0 && h.disk_gb >= 8 &&
      can(regex("^[a-z]([a-z0-9-]*[a-z0-9])?$", name)) && length("${name}-${h.vm_id}") <= 63 &&
      can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", h.mac_address)) &&
      h.node_name != "" && h.template_file_id != "" && h.datastore_id != "" && h.bridge != ""
    ])
    error_message = "Guests require valid IDs, sizing, app-name keys, MACs, and existing infrastructure references; generated names must fit a DNS label."
  }
  validation {
    condition     = length(distinct([for h in values(var.apps_hosts) : h.vm_id])) == length(var.apps_hosts)
    error_message = "Guest IDs must be unique within the deployment."
  }
  validation {
    condition     = length(distinct([for h in values(var.apps_hosts) : lower(h.mac_address)])) == length(var.apps_hosts)
    error_message = "Guest MAC addresses must be unique within the deployment."
  }
  validation {
    condition = alltrue(flatten([
      for h in values(var.apps_hosts) : [for r in h.ingress_rules :
        contains(["tcp", "udp"], r.protocol) && r.port >= 1 && r.port <= 65535 &&
        floor(r.port) == r.port && can(cidrhost(r.source_cidr, 0))
      ]
    ]))
    error_message = "Ingress rules require TCP or UDP, an integer port, and an explicit source CIDR."
  }
}

variable "nodes" {
  description = "Private metadata for existing parent nodes, used by the established pct inventory transport. No node resources are managed."
  type        = map(object({ role = string }))
}

variable "domain" {
  description = "Private DHCP DNS suffix used for guest and parent-node connection targets."
  type        = string
  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]*[a-z0-9]$", var.domain))
    error_message = "Supply a nonempty DNS suffix."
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
