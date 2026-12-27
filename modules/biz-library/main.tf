locals {
  # Fixed guest capacity is declared once per guest here; growing a guest
  # changes only this block.
  capacity = {
    nomad = {
      cpu_cores    = 4
      memory_mb    = 8192
      swap_mb      = 2048
      root_disk_gb = 32
      data_size    = "1024G"
      data_path    = "/var/nomad/library"
    }
    forgejo = {
      cpu_cores    = 2
      memory_mb    = 4096
      swap_mb      = 1024
      root_disk_gb = 16
      data_size    = "300G"
      data_path    = "/var/lib/forgejo"
    }
  }
}

resource "proxmox_virtual_environment_container" "library" {
  for_each = var.library_hosts

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  tags          = [each.key, "library"]
  unprivileged  = true
  protection    = false
  started       = true
  start_on_boot = true

  cpu {
    cores = local.capacity[each.key].cpu_cores
    limit = local.capacity[each.key].cpu_cores
    units = 100
  }
  memory {
    dedicated = local.capacity[each.key].memory_mb
    swap      = local.capacity[each.key].swap_mb
  }
  disk {
    datastore_id = each.value.datastore_id
    size         = local.capacity[each.key].root_disk_gb
  }
  operating_system {
    template_file_id = each.value.template_file_id
    type             = "debian"
  }
  # An API token may set only nesting at create time; the node converge
  # applies the remaining features, so drift is ignored here.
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
    volume    = each.value.data_datastore_id
    size      = local.capacity[each.key].data_size
    path      = local.capacity[each.key].data_path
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
    ignore_changes = [features]

    precondition {
      condition     = contains(keys(var.nodes), each.value.node_name)
      error_message = "Every library guest must reference a supplied existing parent node."
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "library" {
  for_each = var.library_hosts

  node_name     = each.value.node_name
  container_id  = proxmox_virtual_environment_container.library[each.key].vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  output_policy = "DROP"
}

resource "proxmox_virtual_environment_firewall_rules" "library" {
  for_each = var.library_hosts

  node_name    = each.value.node_name
  container_id = proxmox_virtual_environment_container.library[each.key].vm_id

  dynamic "rule" {
    for_each = flatten([
      for route in var.ingress : [
        for source in route.source_cidrs : {
          protocol    = "tcp"
          port        = route.port
          source_cidr = source
        } if route.host == each.key
      ]
    ])
    content {
      type    = "in"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      source  = rule.value.source_cidr
      comment = "Declared library application access"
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
      comment = "Declared DNS resolver access"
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

  depends_on = [proxmox_virtual_environment_firewall_options.library]
}
