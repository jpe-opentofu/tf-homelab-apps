locals {
  guest_names = { for name, host in var.nexus_hosts : name => "${name}-${host.vm_id}" }

  storage_datasets = {
    for name, host in var.nexus_hosts : "${name}/blob_store" => {
      app               = name
      name              = "blob_store"
      node              = host.node_name
      pool              = host.blob_store.pool
      dataset           = host.blob_store.dataset
      mountpoint        = host.blob_store.host_path
      quota             = "100G"
      properties        = host.blob_store.properties
      snapshot_template = host.blob_store.snapshot_template
      replicated        = host.blob_store.replicated
    }
  }

  inventory = {
    containers = {
      for name, host in var.nexus_hosts : local.guest_names[name] => {
        hostname           = local.guest_names[name]
        fqdn               = "${local.guest_names[name]}.${var.domain}"
        ip                 = "${local.guest_names[name]}.${var.domain}"
        mac                = host.mac_address
        vmid               = proxmox_virtual_environment_container.nexus[name].vm_id
        node               = host.node_name
        tags               = [name, "package-cache"]
        ansible_connection = "community.proxmox.proxmox_pct_remote"
        ansible_pct_vmid   = proxmox_virtual_environment_container.nexus[name].vm_id
        proxmox_vmid       = proxmox_virtual_environment_container.nexus[name].vm_id
        storage_mounts = [{
          volume = host.blob_store.host_path
          path   = "/var/nexus/blobs"
          backup = false
        }]
      }
    }
    storage_datasets = local.storage_datasets
    nodes = {
      for name, node in var.nodes : name => node
      if contains([for host in values(var.nexus_hosts) : host.node_name], name)
    }
    domain     = var.domain
    constants  = {}
    docker_vms = {}
  }
}

resource "aws_s3_object" "inventory" {
  bucket       = var.inventory_bucket
  key          = var.inventory_key
  content      = jsonencode(local.inventory)
  content_type = "application/json"

  depends_on = [proxmox_virtual_environment_firewall_rules.nexus]
}

output "ansible_inventory" {
  description = "Scoped Nexus guest inventory, without provider credentials or application secrets."
  value       = local.inventory
  sensitive   = true
}
