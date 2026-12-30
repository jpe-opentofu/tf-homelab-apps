locals {
  guest_names = { for name, host in var.library_hosts : name => "${name}-${host.vm_id}" }

  inventory = {
    containers = {
      for name, host in var.library_hosts : local.guest_names[name] => {
        hostname           = local.guest_names[name]
        fqdn               = "${local.guest_names[name]}.${var.domain}"
        ip                 = "${local.guest_names[name]}.${var.domain}"
        mac                = host.mac_address
        vmid               = proxmox_virtual_environment_container.library[name].vm_id
        node               = host.node_name
        cpu_cores          = proxmox_virtual_environment_container.library[name].cpu[0].cores
        memory_mb          = proxmox_virtual_environment_container.library[name].memory[0].dedicated
        disk_gb            = proxmox_virtual_environment_container.library[name].disk[0].size
        datastore          = proxmox_virtual_environment_container.library[name].disk[0].datastore_id
        tags               = [name, "library"]
        ansible_connection = "community.proxmox.proxmox_pct_remote"
        ansible_pct_vmid   = proxmox_virtual_environment_container.library[name].vm_id
        proxmox_vmid       = proxmox_virtual_environment_container.library[name].vm_id
      }
    }
    nodes = {
      for name, node in var.nodes : name => node
      if contains([for host in values(var.library_hosts) : host.node_name], name)
    }
    domain     = var.domain
    constants  = {}
    docker_vms = {}
    ingress = [for route in var.ingress : {
      name     = route.name
      hostname = route.hostname
      group    = route.group
      port     = route.port
      ip       = "${local.guest_names[route.host]}.${var.domain}"
      sso      = route.sso
      public   = route.public
      ui       = route.ui
      scheme   = route.scheme
    }]
  }
}

resource "aws_s3_object" "inventory" {
  bucket       = var.inventory_bucket
  key          = var.inventory_key
  content      = jsonencode(local.inventory)
  content_type = "application/json"

  depends_on = [proxmox_virtual_environment_firewall_rules.library]
}

output "ansible_inventory" {
  description = "Scoped library guest inventory, without provider credentials or application secrets."
  value       = local.inventory
  sensitive   = true
}
