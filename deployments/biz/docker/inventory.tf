locals {
  guest_names = { for name, host in var.apps_hosts : name => "${name}-${host.vm_id}" }

  inventory = {
    containers = {
      for name, h in var.apps_hosts : local.guest_names[name] => {
        hostname           = local.guest_names[name]
        fqdn               = "${local.guest_names[name]}.${var.domain}"
        ip                 = "${local.guest_names[name]}.${var.domain}"
        mac                = h.mac_address
        vmid               = proxmox_virtual_environment_container.apps[name].vm_id
        node               = h.node_name
        tags               = sort(distinct(concat(["apps", "docker"], h.tags)))
        ansible_connection = "community.proxmox.proxmox_pct_remote"
        ansible_pct_vmid   = proxmox_virtual_environment_container.apps[name].vm_id
        proxmox_vmid       = proxmox_virtual_environment_container.apps[name].vm_id
      }
    }
    nodes        = { for name, node in var.nodes : name => node if contains([for host in values(var.apps_hosts) : host.node_name], name) }
    domain       = var.domain
    apps_catalog = var.apps_catalog
    ingress = [for route in var.ingress : {
      name     = route.name
      hostname = route.hostname
      group    = route.group
      port     = route.port
      ip       = try("${local.guest_names[route.host]}.${var.domain}", "")
      sso      = route.sso
      public   = route.public
      ui       = route.ui
      scheme   = route.scheme
    }]
  }
  local_catalog_groups = concat(
    [for app in values(var.apps_catalog.apps) : app.host_group if app.enabled && contains(app.infrastructure, "biz_docker")],
    [for dep in values(var.apps_catalog.dependencies) : dep.host_group if contains(dep.infrastructure, "biz_docker")]
  )
}

resource "aws_s3_object" "inventory" {
  bucket       = var.inventory_bucket
  key          = var.inventory_key
  content      = jsonencode(local.inventory)
  content_type = "application/json"

  lifecycle {
    precondition {
      condition     = alltrue([for group in local.local_catalog_groups : anytrue([for host in values(var.apps_hosts) : contains(host.tags, group)])])
      error_message = "Every catalog group assigned to biz_docker must match a managed guest tag."
    }
    precondition {
      condition     = alltrue([for route in var.ingress : contains(keys(var.apps_hosts), route.host)])
      error_message = "Every published ingress backend must belong to this workspace."
    }
  }
  depends_on = [proxmox_virtual_environment_firewall_rules.apps]
}

output "ansible_inventory" {
  description = "Scoped private inventory, without provider credentials or application secrets."
  value       = local.inventory
  sensitive   = true
}
