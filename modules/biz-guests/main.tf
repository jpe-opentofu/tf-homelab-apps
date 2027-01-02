locals {
  # Fixed capacity of each app. Growing a guest changes only this block.
  apps = {
    forgejo = {
      tag          = "library"
      cpu_cores    = 2
      memory_mb    = 4096
      swap_mb      = 1024
      root_disk_gb = 16
      data_size    = "300G"
      data_path    = "/var/lib/forgejo"
    }
    nexus = {
      tag          = "package-cache"
      cpu_cores    = 4
      memory_mb    = 8192
      swap_mb      = 2048
      root_disk_gb = 16
      data_size    = "100G"
      data_path    = "/var/nexus/blobs"
    }
    nomad = {
      tag          = "library"
      cpu_cores    = 4
      memory_mb    = 8192
      swap_mb      = 2048
      root_disk_gb = 32
      data_size    = "1024G"
      data_path    = "/var/nomad/library"
    }
  }
}

resource "proxmox_virtual_environment_container" "guest" {
  for_each = var.guests

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  tags          = [each.key, local.apps[each.key].tag]
  unprivileged  = true
  protection    = false
  started       = true
  start_on_boot = true

  cpu {
    cores = local.apps[each.key].cpu_cores
    limit = local.apps[each.key].cpu_cores
    units = 100
  }
  memory {
    dedicated = local.apps[each.key].memory_mb
    swap      = local.apps[each.key].swap_mb
  }
  disk {
    datastore_id = each.value.datastore_id
    size         = local.apps[each.key].root_disk_gb
  }
  operating_system {
    template_file_id = each.value.template_file_id
    type             = "debian"
  }
  # systemd in an unprivileged guest needs nesting for its own mounts. An API
  # token may set no other feature, the node converge applies the rest.
  features {
    nesting = true
  }
  initialization {
    hostname = local.guest_names[each.key]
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
    size      = local.apps[each.key].data_size
    path      = local.apps[each.key].data_path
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
      error_message = "Every guest must reference a supplied existing parent node."
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "guest" {
  for_each = var.guests

  node_name     = each.value.node_name
  container_id  = proxmox_virtual_environment_container.guest[each.key].vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  output_policy = "DROP"
}

resource "proxmox_virtual_environment_firewall_rules" "guest" {
  for_each = var.guests

  node_name    = each.value.node_name
  container_id = proxmox_virtual_environment_container.guest[each.key].vm_id

  dynamic "rule" {
    for_each = concat(flatten([
      for route in var.ingress : [
        for source in route.source_cidrs : {
          protocol    = "tcp"
          port        = route.port
          source_cidr = source
        } if route.host == each.key
      ]
    ]), each.value.ingress_rules)
    content {
      type    = "in"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      source  = rule.value.source_cidr
      comment = "Declared ${title(each.key)} application access"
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

  depends_on = [proxmox_virtual_environment_firewall_options.guest]
}
