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
    ingress_rules = list(object({
      protocol    = string
      port        = number
      source_cidr = string
    }))
    egress_rules = list(object({
      protocol  = string
      port      = number
      dest_cidr = string
    }))
    blob_store = object({
      pool              = string
      dataset           = string
      host_path         = string
      snapshot_template = optional(string, "critical")
      replicated        = optional(bool, true)
      properties        = optional(map(string), {})
    })
  }))

  validation {
    condition = length(var.nexus_hosts) == 1 && contains(keys(var.nexus_hosts), "nexus") && alltrue([
      for name, host in var.nexus_hosts :
      host.vm_id >= 100 && floor(host.vm_id) == host.vm_id &&
      can(regex("^[a-z]([a-z0-9-]*[a-z0-9])?$", name)) && length("${name}-${host.vm_id}") <= 63 &&
      trimspace(host.node_name) != "" && trimspace(host.template_file_id) != "" &&
      trimspace(host.datastore_id) != "" && trimspace(host.bridge) != "" &&
      host.vlan_id >= 1 && host.vlan_id <= 4094 && floor(host.vlan_id) == host.vlan_id &&
      can(regex("^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$", host.mac_address)) &&
      length(host.ingress_rules) > 0 && alltrue([
        for rule in host.ingress_rules : rule.protocol == "tcp" && rule.port == 8081 && can(cidrhost(rule.source_cidr, 0))
      ]) && length(host.egress_rules) > 1 &&
      contains([for rule in host.egress_rules : rule.protocol], "udp") &&
      contains([for rule in host.egress_rules : rule.protocol], "tcp") && alltrue([
        for rule in host.egress_rules : contains(["tcp", "udp"], rule.protocol) && rule.port == 53 &&
        can(cidrhost(rule.dest_cidr, 0)) && !endswith(rule.dest_cidr, "/0")
      ])
    ])
    error_message = "The private Nexus assignment must name one valid nexus guest, VLAN, MAC, node, existing template and datastore, TCP/8081 client CIDRs, and explicit TCP/UDP DNS destinations."
  }

  validation {
    condition = alltrue([
      for host in values(var.nexus_hosts) :
      trimspace(host.blob_store.pool) != "" &&
      can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*$", host.blob_store.pool)) &&
      can(regex("^[A-Za-z0-9][A-Za-z0-9_.-]*(/[A-Za-z0-9][A-Za-z0-9_.-]*)*$", host.blob_store.dataset)) &&
      !can(regex("(^|/)\\.\\.($|/)", host.blob_store.dataset)) &&
      startswith(host.blob_store.host_path, "/") && !endswith(host.blob_store.host_path, "/") &&
      trimspace(host.blob_store.snapshot_template) != ""
    ])
    error_message = "The private Nexus blob store must name a valid persistent host dataset and snapshot policy."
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
    condition     = can(regex("^apps/biz/nexus/[a-zA-Z0-9_-]+\\.json$", var.inventory_key))
    error_message = "The Nexus inventory key must be under apps/biz/nexus/."
  }
}
