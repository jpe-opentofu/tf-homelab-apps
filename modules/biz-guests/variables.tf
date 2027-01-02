variable "guests" {
  description = "The private guest assignment, keyed by app name."
  type = map(object({
    vm_id            = number
    node_name        = string
    template_file_id = string
    datastore_id     = string
    bridge           = string
    vlan_id          = number
    mac_address      = string
    ingress_rules = optional(list(object({
      protocol    = string
      port        = number
      source_cidr = string
    })), [])
    egress_rules = list(object({
      protocol  = string
      port      = number
      dest_cidr = string
    }))
    data_datastore_id = string
  }))

  validation {
    condition = alltrue([
      for name, host in var.guests :
      contains(keys(local.apps), name) &&
      host.vm_id >= 100 && floor(host.vm_id) == host.vm_id && length("${name}-${host.vm_id}") <= 63 &&
      trimspace(host.node_name) != "" && trimspace(host.template_file_id) != "" &&
      trimspace(host.datastore_id) != "" && trimspace(host.data_datastore_id) != "" && trimspace(host.bridge) != "" &&
      host.vlan_id >= 1 && host.vlan_id <= 4094 && floor(host.vlan_id) == host.vlan_id &&
      can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", host.mac_address))
    ])
    error_message = "Each guest must be a known app with a valid ID, VLAN and MAC address, and name its node, template, bridge, and root and data datastores."
  }
  validation {
    condition = alltrue([
      for host in values(var.guests) :
      anytrue([for rule in host.egress_rules : rule.protocol == "udp" && rule.port == 53]) &&
      anytrue([for rule in host.egress_rules : rule.protocol == "tcp" && rule.port == 53]) && alltrue([
        for rule in host.egress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port != 443 &&
        rule.port >= 1 && rule.port <= 65535 && floor(rule.port) == rule.port &&
        can(cidrhost(rule.dest_cidr, 0)) && !endswith(rule.dest_cidr, "/0")
      ])
    ])
    error_message = "Each guest must name its TCP and UDP DNS destinations, and only egress rules with an explicit destination and a port other than 443."
  }
  validation {
    condition = alltrue([
      for host in values(var.guests) : alltrue([
        for rule in host.ingress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port != 8081 &&
        rule.port >= 1 && rule.port <= 65535 && floor(rule.port) == rule.port &&
        can(cidrhost(rule.source_cidr, 0)) && !endswith(rule.source_cidr, "/0")
      ])
    ])
    error_message = "Ingress rules must have an explicit source and a port other than 8081, which only the route opens."
  }
  validation {
    condition = alltrue([
      for name, host in var.guests :
      length(host.ingress_rules) == 0 && alltrue([for rule in host.egress_rules : rule.port == 53])
      if local.apps[name].tag == "library"
    ])
    error_message = "Library guests take no ingress rules, and their egress rules name only DNS destinations."
  }
  validation {
    condition     = length(distinct([for host in values(var.guests) : host.vm_id])) == length(var.guests)
    error_message = "Guest IDs must be unique within the deployment."
  }
  validation {
    condition     = length(distinct([for host in values(var.guests) : lower(host.mac_address)])) == length(var.guests)
    error_message = "Guest MAC addresses must be unique within the deployment."
  }
}

variable "ingress" {
  description = "The private route declarations and the source addresses allowed to reach each guest."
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

  validation {
    condition = alltrue([for route in var.ingress :
      contains(keys(var.guests), route.host) &&
      trimspace(route.name) != "" && trimspace(route.hostname) != "" && trimspace(route.group) != "" &&
      route.port >= 1 && route.port <= 65535 && floor(route.port) == route.port &&
      length(route.source_cidrs) > 0 && alltrue([for source in route.source_cidrs :
        can(cidrhost(source, 0)) && can(regex("/(32|128)$", source))
      ])
    ])
    error_message = "Each route must name an assigned guest, a port, and explicit proxy host source addresses."
  }
  validation {
    condition = !contains(keys(var.guests), "nexus") || (
      length(var.ingress) == 1 && alltrue([for route in var.ingress :
        route.name == "nexus-package-cache" && route.hostname == "nexus-package-cache" &&
        route.port == 8081 && route.scheme == "http" && !route.sso && !route.public
      ])
    )
    error_message = "The Nexus package-cache route must be the only one, private, unauthenticated, and HTTP to port 8081."
  }
}

variable "nodes" {
  description = "Private metadata for existing parent nodes used by the pct inventory transport."
  type        = map(object({ role = string }))
}

variable "domain" {
  description = "Private DNS suffix used for the DHCP guest identity."
  type        = string
}

variable "inventory_bucket" {
  description = "Existing private inventory bucket."
  type        = string
}

variable "inventory_key" {
  description = "Dedicated private inventory object for these guests."
  type        = string
}
