resource "proxmox_virtual_environment_container" "apps" {
  for_each = var.apps_hosts

  node_name     = each.value.node_name
  vm_id         = each.value.vm_id
  tags          = sort(distinct(concat(["apps", "docker"], each.value.tags)))
  unprivileged  = true
  protection    = false
  started       = true
  start_on_boot = true

  cpu {
    cores = each.value.cpu_cores
    limit = coalesce(each.value.cpu_limit, each.value.cpu_cores)
    units = each.value.cpu_units
  }
  memory {
    dedicated = each.value.memory_mb
    swap      = each.value.swap_mb
  }
  disk {
    datastore_id = each.value.datastore_id
    size         = each.value.disk_gb
  }
  operating_system {
    template_file_id = each.value.template_file_id
    type             = "debian"
  }
  # An API token may set only nesting at create time; keyctl and fuse are
  # root@pam-only, so the node converge applies them and drift is ignored here.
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
  network_interface {
    name        = "eth0"
    bridge      = each.value.bridge
    vlan_id     = each.value.vlan_id
    mac_address = each.value.mac_address
    firewall    = true
  }

  lifecycle {
    # The converge attaches devices on the node, because Proxmox VE accepts them only from root@pam.
    ignore_changes = [device_passthrough, features, mount_point]

    precondition {
      condition     = contains(keys(var.nodes), each.value.node_name)
      error_message = "Every managed guest must reference a supplied inventory node."
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "apps" {
  for_each = var.apps_hosts

  node_name     = each.value.node_name
  container_id  = proxmox_virtual_environment_container.apps[each.key].vm_id
  enabled       = true
  dhcp          = true
  input_policy  = "DROP"
  output_policy = "DROP"
}

resource "proxmox_virtual_environment_firewall_rules" "apps" {
  for_each = var.apps_hosts

  node_name    = each.value.node_name
  container_id = proxmox_virtual_environment_container.apps[each.key].vm_id

  dynamic "rule" {
    for_each = concat(each.value.ingress_rules, flatten([
      for route in var.ingress : [for source in route.source_cidrs : {
        protocol    = "tcp"
        port        = route.port
        source_cidr = source
      }] if route.host == each.key
    ]))
    content {
      type    = "in"
      action  = "ACCEPT"
      enabled = true
      proto   = rule.value.protocol
      dport   = tostring(rule.value.port)
      source  = rule.value.source_cidr
      comment = "Declared application access"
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

  # Rules match in order: private ranges are refused before HTTPS is allowed.
  dynamic "rule" {
    for_each = each.value.https_egress ? [
      { action = "DROP", dest = "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16", comment = "No HTTPS to private ranges" },
      { action = "ACCEPT", dest = null, comment = "HTTPS; the network gateway limits the web domains" },
    ] : []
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
  depends_on = [proxmox_virtual_environment_firewall_options.apps]
}
