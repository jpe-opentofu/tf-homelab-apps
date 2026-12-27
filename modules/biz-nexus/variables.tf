variable "nexus_hosts" {
  description = "The private Nexus guest assignment, keyed by its app key."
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
    blob_store_datastore_id = string
  }))

  validation {
    condition = length(var.nexus_hosts) == 1 && contains(keys(var.nexus_hosts), "nexus") && alltrue([
      for name, host in var.nexus_hosts :
      host.vm_id >= 100 && floor(host.vm_id) == host.vm_id &&
      can(regex("^[a-z]([a-z0-9-]*[a-z0-9])?$", name)) && length("${name}-${host.vm_id}") <= 63 &&
      trimspace(host.node_name) != "" && trimspace(host.template_file_id) != "" &&
      trimspace(host.datastore_id) != "" && trimspace(host.blob_store_datastore_id) != "" && trimspace(host.bridge) != "" &&
      host.vlan_id >= 1 && host.vlan_id <= 4094 && floor(host.vlan_id) == host.vlan_id &&
      can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", host.mac_address)) &&
      anytrue([for rule in host.egress_rules : rule.protocol == "udp" && rule.port == 53]) &&
      anytrue([for rule in host.egress_rules : rule.protocol == "tcp" && rule.port == 53]) && alltrue([
        for rule in host.egress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port != 443 &&
        rule.port >= 1 && rule.port <= 65535 && floor(rule.port) == rule.port &&
        can(cidrhost(rule.dest_cidr, 0)) && !endswith(rule.dest_cidr, "/0")
        ]) && alltrue([
        for rule in host.ingress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port != 8081 &&
        rule.port >= 1 && rule.port <= 65535 && floor(rule.port) == rule.port &&
        can(cidrhost(rule.source_cidr, 0)) && !endswith(rule.source_cidr, "/0")
      ])
    ])
    error_message = "The private Nexus assignment must name one valid guest, VLAN, MAC, node, existing template, root and blob-store datastores, TCP and UDP DNS destinations, only egress rules with an explicit destination and a port other than 443, and only ingress rules with an explicit source and a port other than 8081."
  }
}

variable "ingress" {
  description = "The single private HTTPS route declaration and the source addresses allowed to reach its Nexus backend."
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
    condition = length(var.ingress) == 1 && alltrue([for route in var.ingress :
      route.name == "nexus-package-cache" && route.host == "nexus" &&
      route.hostname == "nexus-package-cache" && trimspace(route.group) != "" &&
      route.port == 8081 && route.scheme == "http" && !route.sso && !route.public &&
      length(route.source_cidrs) > 0 && alltrue([for source in route.source_cidrs :
        can(cidrhost(source, 0)) && can(regex("/(32|128)$", source))
      ])
    ])
    error_message = "The Nexus package-cache route must be private, unauthenticated, HTTP to port 8081, and restricted to explicit proxy host addresses."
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
  description = "Dedicated private inventory object for the Nexus guest."
  type        = string
  validation {
    condition     = can(regex("^ansible_inventory/[a-zA-Z0-9_-]+\\.json$", var.inventory_key))
    error_message = "The Nexus inventory key must be under ansible_inventory/, where the shared inventory loader reads guests."
  }
}
