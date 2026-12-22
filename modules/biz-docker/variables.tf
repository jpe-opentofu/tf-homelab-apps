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
    # CPU caps. Null cpu_limit caps at cpu_cores; 0 would mean unlimited and is rejected.
    cpu_limit = optional(number)
    cpu_units = optional(number, 100)
    memory_mb = optional(number, 2048)
    swap_mb   = optional(number, 512)
    disk_gb   = number
    data_mounts = optional(map(object({
      pool              = string
      dataset           = string
      host_path         = string
      quota             = optional(string)
      properties        = optional(map(string), {})
      snapshot_template = optional(string, "critical")
      replicated        = optional(bool, true)
      mount_points = map(object({
        source_path = string
        path        = string
        backup      = optional(bool, false)
      }))
    })), {})
    ingress_rules = optional(list(object({
      protocol    = string
      port        = number
      source_cidr = string
    })), [])
    egress_rules = optional(list(object({
      protocol  = string
      port      = number
      dest_cidr = string
    })), [])
    # HTTPS to any public address, for a guest whose network gateway admits only its declared web domains.
    https_egress = optional(bool, false)
  }))
  validation {
    condition = alltrue([
      for name, h in var.apps_hosts : h.vm_id >= 100 && floor(h.vm_id) == h.vm_id &&
      h.cpu_cores >= 1 && floor(h.cpu_cores) == h.cpu_cores && h.memory_mb >= 512 &&
      (h.cpu_limit == null ? true : (h.cpu_limit > 0 && h.cpu_limit <= h.cpu_cores)) &&
      h.cpu_units >= 1 && h.cpu_units <= 10000 && floor(h.cpu_units) == h.cpu_units &&
      floor(h.memory_mb) == h.memory_mb && h.swap_mb >= max(256, ceil(h.memory_mb / 4)) &&
      floor(h.swap_mb) == h.swap_mb && h.disk_gb >= 8 &&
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
  validation {
    condition = alltrue(flatten([
      for h in values(var.apps_hosts) : [for r in h.egress_rules :
        contains(["tcp", "udp"], r.protocol) && r.port >= 1 && r.port <= 65535 &&
        floor(r.port) == r.port && can(cidrhost(r.dest_cidr, 0)) && !endswith(r.dest_cidr, "/0")
      ]
    ]))
    error_message = "Egress rules require TCP or UDP, an integer port, and an explicit destination CIDR narrower than every address."
  }
  validation {
    condition = alltrue(flatten([
      for h in values(var.apps_hosts) : [
        for data in values(h.data_mounts) :
        data.pool != "" &&
        can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*$", data.pool)) &&
        can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*(/[A-Za-z0-9][A-Za-z0-9_.-]*)*$", data.dataset)) &&
        !can(regex("(^|/)\\.\\.($|/)", data.dataset)) &&
        startswith(data.host_path, "/") && !endswith(data.host_path, "/") &&
        data.snapshot_template != "" && length(data.mount_points) > 0 &&
        alltrue([for mount in values(data.mount_points) :
          mount.source_path != "" && !startswith(mount.source_path, "/") &&
          !can(regex("(^|/)\\.\\.($|/)", mount.source_path)) &&
          startswith(mount.path, "/") && mount.path != "/" &&
          can(regex("^/[A-Za-z0-9._/-]+$", mount.path))
        ])
      ]
    ]))
    error_message = "Persistent data mounts require a valid ZFS pool/dataset, absolute host and guest paths, safe relative source paths, a snapshot policy, and at least one mount point."
  }
}

variable "app_secret_paths" {
  description = "Private OpenBao KV v2 path references keyed by app for application, admin, and database passwords. Values are generated and never returned in inventory outputs."
  type = map(object({
    app_secret = object({
      mount = string
      path  = string
      field = string
    })
    break_glass_admin_password = object({
      mount = string
      path  = string
      field = string
    })
    secondary_admin_password = object({
      mount = string
      path  = string
      field = string
    })
    database_password = object({
      mount = string
      path  = string
      field = string
    })
  }))
  default = {}

  validation {
    condition = alltrue(flatten([
      for paths in values(var.app_secret_paths) : [
        for secret in values(paths) :
        trimspace(secret.mount) != "" && trimspace(secret.path) != "" && trimspace(secret.field) != ""
      ]
    ]))
    error_message = "Each app, admin, and database secret must name a KV v2 mount, path, and field from private workspace inputs."
  }
  validation {
    condition = alltrue([
      for app_name in keys(var.app_secret_paths) : try(
        contains(keys(var.apps_hosts), app_name) &&
        length([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]) == 1,
        false
      )
    ])
    error_message = "Every app with generated secrets must match exactly one database consumer by name."
  }
  validation {
    condition = length(toset(flatten([
      for paths in values(var.app_secret_paths) : [
        for secret in values(paths) : jsonencode([secret.mount, secret.path, secret.field])
      ]
      ]))) == length(flatten([
      for paths in values(var.app_secret_paths) : values(paths)
    ]))
    error_message = "Each generated secret must own a unique OpenBao KV v2 mount, path and field across all apps."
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

variable "syslog_port_map" {
  description = "Standard syslog frontend ports keyed by platform family."
  type        = map(object({ standard = number }))
  validation {
    condition = contains(keys(var.syslog_port_map), "linux") && alltrue([
      for ports in values(var.syslog_port_map) : ports.standard == floor(ports.standard) && ports.standard >= 1 && ports.standard <= 65535
    ])
    error_message = "syslog_port_map must include the linux family, and every standard port must be an integer from 1 to 65535."
  }
}

variable "apt_cache_urls" {
  description = "Platform apt cache URLs, probed in list order by guests."
  type        = list(string)
  validation {
    condition     = length(var.apt_cache_urls) > 0 && alltrue([for url in var.apt_cache_urls : can(regex("^https?://[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:[0-9]{1,5})?(/[^?#[:space:]]*)?$", url))])
    error_message = "apt_cache_urls must list at least one http(s) URL."
  }
}

variable "registry_urls" {
  description = "Platform container registry cache URLs. Empty when the platform publishes no registry."
  type        = list(string)
  default     = []
  validation {
    condition     = alltrue([for url in var.registry_urls : can(regex("^https?://[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?(:[0-9]{1,5})?$", url))])
    error_message = "registry_urls must list http(s) URLs without a path."
  }
}
