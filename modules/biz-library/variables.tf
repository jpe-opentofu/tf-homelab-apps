variable "library_hosts" {
  description = "The private library guest assignment, keyed by app name."
  type = map(object({
    vm_id            = number
    node_name        = string
    template_file_id = string
    datastore_id     = string
    bridge           = string
    vlan_id          = number
    mac_address      = string
    egress_rules = list(object({
      protocol  = string
      port      = number
      dest_cidr = string
    }))
    data_datastore_id = string
  }))

  validation {
    condition = length(var.library_hosts) == 2 && contains(keys(var.library_hosts), "nomad") && contains(keys(var.library_hosts), "forgejo") && alltrue([
      for name, host in var.library_hosts :
      host.vm_id >= 100 && floor(host.vm_id) == host.vm_id &&
      can(regex("^[a-z]([a-z0-9-]*[a-z0-9])?$", name)) && length("${name}-${host.vm_id}") <= 63 &&
      trimspace(host.node_name) != "" && trimspace(host.template_file_id) != "" &&
      trimspace(host.datastore_id) != "" && trimspace(host.data_datastore_id) != "" && trimspace(host.bridge) != "" &&
      host.vlan_id >= 1 && host.vlan_id <= 4094 && floor(host.vlan_id) == host.vlan_id &&
      can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", host.mac_address)) &&
      length(host.egress_rules) > 1 &&
      contains([for rule in host.egress_rules : rule.protocol], "udp") &&
      contains([for rule in host.egress_rules : rule.protocol], "tcp") && alltrue([
        for rule in host.egress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port == 53 &&
        can(cidrhost(rule.dest_cidr, 0)) && !endswith(rule.dest_cidr, "/0")
      ])
    ])
    error_message = "The private library assignment must name the nomad and forgejo guests with valid VLANs, MACs, nodes, existing templates, root and data-store datastores, and explicit TCP/UDP DNS destinations."
  }
  validation {
    condition     = length(distinct([for host in values(var.library_hosts) : host.vm_id])) == length(var.library_hosts)
    error_message = "Guest IDs must be unique within the deployment."
  }
  validation {
    condition     = length(distinct([for host in values(var.library_hosts) : lower(host.mac_address)])) == length(var.library_hosts)
    error_message = "Guest MAC addresses must be unique within the deployment."
  }
}

variable "ingress" {
  description = "The private route declarations and the source addresses allowed to reach each library guest."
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
      contains(keys(var.library_hosts), route.host) &&
      trimspace(route.name) != "" && trimspace(route.hostname) != "" && trimspace(route.group) != "" &&
      route.port >= 1 && route.port <= 65535 && floor(route.port) == route.port &&
      length(route.source_cidrs) > 0 && alltrue([for source in route.source_cidrs :
        can(cidrhost(source, 0)) && can(regex("/(32|128)$", source))
      ])
    ])
    error_message = "Each library route must name an assigned guest, a port, and explicit proxy host source addresses."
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
  description = "Dedicated private inventory object for the library guests."
  type        = string
  validation {
    condition     = can(regex("^apps/biz/library/[a-zA-Z0-9_-]+\\.json$", var.inventory_key))
    error_message = "The library inventory key must be under apps/biz/library/."
  }
}
