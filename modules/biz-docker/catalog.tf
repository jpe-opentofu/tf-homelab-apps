variable "apps_catalog" {
  description = "Private version 1 apps contract, shared unchanged with the Ansible consumer. Database consumers carry secret path references, never values."
  type = object({
    version = number
    apps = map(object({
      area           = string
      enabled        = bool
      role           = string
      host_group     = string
      infrastructure = list(string)
      dependencies   = list(string)
      hostname_label = optional(string, null)
      auth = optional(object({
        provider     = string
        policy       = string
        bypass_paths = list(string)
      }), null)
      monitoring = optional(object({
        probe = object({
          path          = string
          expect_status = number
        })
      }), null)
      build_host = optional(object({
        address      = string
        user         = string
        ssh_host_key = string
        args         = optional(map(string), {})
      }), null)
    }))
    dependencies = map(object({
      infrastructure = list(string)
      role           = string
      host_group     = string
    }))
    areas = optional(map(object({
      opentofu = object({
        repo = string
        root = string
      })
      ansible = object({
        repo = string
      })
    })), null)
    database_consumers = optional(list(object({
      name        = string
      cluster     = string
      source_area = string
      password_secret = object({
        service  = string
        instance = string
        access   = string
        kind     = string
      })
      extensions       = optional(list(string))
      connection_limit = optional(number)
    })), [])
  })
  validation {
    condition     = var.apps_catalog.version == 1
    error_message = "Only apps_catalog version 1 is supported."
  }
  validation {
    condition = alltrue(flatten([
      for app in values(var.apps_catalog.apps) : [for dep in app.dependencies : contains(keys(var.apps_catalog.dependencies), dep)]
    ]))
    error_message = "Every catalog dependency must be declared."
  }
  validation {
    condition = (
      length(distinct([for consumer in var.apps_catalog.database_consumers : consumer.name])) == length(var.apps_catalog.database_consumers) &&
      alltrue([for consumer in var.apps_catalog.database_consumers :
        trimspace(consumer.name) != "" && trimspace(consumer.cluster) != "" && trimspace(consumer.source_area) != "" &&
        trimspace(consumer.password_secret.service) != "" && trimspace(consumer.password_secret.instance) != "" &&
        trimspace(consumer.password_secret.access) != "" && trimspace(consumer.password_secret.kind) != "" &&
        (consumer.extensions == null || alltrue([for extension in consumer.extensions : trimspace(extension) != ""])) &&
        (consumer.connection_limit == null || (consumer.connection_limit >= 1 && floor(consumer.connection_limit) == consumer.connection_limit))
      ])
    )
    error_message = "Database consumers require unique names, cluster/source-area identifiers, complete secret identity fields, and valid optional extensions and connection limits."
  }
}

variable "ingress" {
  description = "Private ingress declarations generate guest TCP firewall rules and inventory route metadata. Upstream platform owns the proxy and DNS; publication alone does not configure either."
  type = list(object({
    name         = string
    host         = string
    hostname     = string
    group        = string
    port         = number
    source_cidrs = list(string)
    sso          = bool
    public       = optional(bool, false)
    ui           = optional(bool, true)
    scheme       = optional(string, "http")
  }))
  default = []
  validation {
    condition = alltrue([for route in var.ingress :
      route.name != "" && route.hostname != "" && route.group != "" &&
      route.port >= 1 && route.port <= 65535 && floor(route.port) == route.port &&
      contains(["http", "https"], route.scheme) && length(route.source_cidrs) > 0 &&
      alltrue([for source in route.source_cidrs : can(cidrhost(source, 0))])
    ])
    error_message = "Ingress entries require a name, hostname, group, integer port, HTTP(S) scheme, and explicit nonempty source CIDRs."
  }
}
