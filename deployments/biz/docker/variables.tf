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
    memory_mb        = optional(number, 2048)
    swap_mb          = optional(number, 512)
    disk_gb          = number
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
        backup      = optional(bool, true)
      }))
    })), {})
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
  description = "Private OpenBao KV v2 path references keyed by app for APP_SECRET and admin passwords. Database password_secret is read from the database-consumer catalog entry. Values are generated and never returned in inventory outputs."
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
  }))
  default = {}

  validation {
    condition = alltrue(flatten([
      for paths in values(var.app_secret_paths) : [
        for secret in values({
          app_secret                 = paths.app_secret
          break_glass_admin_password = paths.break_glass_admin_password
          secondary_admin_password   = paths.secondary_admin_password
        }) : trimspace(secret.mount) != "" && trimspace(secret.path) != "" && trimspace(secret.field) != ""
      ]
    ]))
    error_message = "Each app and admin secret must name a KV v2 mount, path, and field from private workspace inputs."
  }
  validation {
    condition = alltrue([
      for app_name in keys(var.app_secret_paths) : try(
        contains(keys(var.apps_hosts), app_name) &&
        length([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]) == 1 &&
        trimspace(one([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]).password_secret.mount) != "" &&
        trimspace(one([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]).password_secret.path) != "" &&
        trimspace(one([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]).password_secret.field) != "",
        false
      )
    ])
    error_message = "Every app with generated secrets must match exactly one database consumer by name with a complete password_secret mount, path, and field."
  }
  validation {
    condition = try(
      length(toset(flatten([
        for app_name, paths in var.app_secret_paths : [
          for secret in concat(
            [paths.app_secret, paths.break_glass_admin_password, paths.secondary_admin_password],
            [one([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]).password_secret]
          ) : jsonencode([secret.mount, secret.path])
        ]
        ]))) == length(flatten([
        for app_name, paths in var.app_secret_paths : [
          for secret in concat(
            [paths.app_secret, paths.break_glass_admin_password, paths.secondary_admin_password],
            [one([for consumer in var.apps_catalog.database_consumers : consumer if consumer.name == app_name]).password_secret]
          ) : jsonencode([secret.mount, secret.path])
        ]
      ])),
      false
    )
    error_message = "Each generated secret must own a unique OpenBao KV v2 mount and path across all apps, including database passwords."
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
