resource "proxmox_virtual_environment_container" "nexus" {
  for_each = var.nexus_hosts

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  tags          = [each.key, "package-cache"]
  unprivileged  = true
  protection    = false
  started       = true
  start_on_boot = true

  cpu {
    cores = 4
    limit = 4
    units = 100
  }
  memory {
    dedicated = 8192
    swap      = 2048
  }
  disk {
    datastore_id = each.value.datastore_id
    size         = 16
  }
  operating_system {
    template_file_id = each.value.template_file_id
    type             = "debian"
  }
  # systemd in an unprivileged guest needs nesting for its own mounts.
  features {
    nesting = true
  }
  initialization {
    hostname = "${each.key}-${each.value.vm_id}"
    dns {
      domain = var.domain
    }
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
  }
  mount_point {
    volume    = each.value.blob_store_datastore_id
    size      = "100G"
    path      = "/var/nexus/blobs"
    backup    = false
    replicate = false
  }
  network_interface {
    name        = "eth0"
    bridge      = each.value.bridge
    vlan_id     = each.value.vlan_id
    mac_address = each.value.mac_address
    firewall    = true
  }

  lifecycle {
    precondition {
      condition     = contains(keys(var.nodes), each.value.node_name)
      error_message = "The Nexus guest must reference a supplied existing parent node."
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "nexus" {
  for_each = var.nexus_hosts

  node_name     = each.value.node_name
  container_id  = proxmox_virtual_environment_container.nexus[each.key].vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  output_policy = "DROP"
}

resource "proxmox_virtual_environment_firewall_rules" "nexus" {
  for_each = var.nexus_hosts

  node_name    = each.value.node_name
  container_id = proxmox_virtual_environment_container.nexus[each.key].vm_id

  dynamic "rule" {
    for_each = concat(flatten([
      for route in var.ingress : [
        for source in route.source_cidrs : {
          protocol    = "tcp"
          port        = route.port
          source_cidr = source
        }
      ]
    ]), each.value.ingress_rules)
    content {
      type    = "in"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      source  = rule.value.source_cidr
      comment = "Declared Nexus application access"
    }
  }

  dynamic "rule" {
    for_each = each.value.egress_rules
    content {
      type    = "out"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      dest    = rule.value.dest_cidr
      comment = "Declared application egress"
    }
  }

  dynamic "rule" {
    for_each = [
      { action = "DROP", dest = "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16", comment = "No HTTPS to private ranges" },
      { action = "ACCEPT", dest = null, comment = "HTTPS through the network gateway" },
    ]
    content {
      type    = "out"
      action  = rule.value.action
      enabled = true
      proto   = "tcp"
      dport   = "443"
      dest    = rule.value.dest
      comment = rule.value.comment
    }
  }

  depends_on = [proxmox_virtual_environment_firewall_options.nexus]
}
