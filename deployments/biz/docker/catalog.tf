variable "apps_catalog" {
  description = "Private version 1 apps selection contract, shared unchanged with the Ansible consumer. Contains no runtime settings or secrets."
  type = object({
    version = number
    apps = map(object({
      area           = string
      enabled        = bool
      role           = string
      host_group     = string
      infrastructure = list(string)
      dependencies   = list(string)
    }))
    dependencies = map(object({
      infrastructure = list(string)
      role           = string
      host_group     = string
    }))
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
