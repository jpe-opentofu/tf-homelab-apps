locals {
  guest_names = { for name, host in var.apps_hosts : name => "${name}-${host.vm_id}" }

  app_mount_points = {
    for app_name, host in var.apps_hosts : app_name => flatten([
      for data in values(host.data_mounts) : [
        for mount in values(data.mount_points) : {
          volume = "${trimsuffix(data.host_path, "/")}/${mount.source_path}"
          path   = mount.path
          backup = mount.backup
        }
      ]
    ])
  }

  app_secret_entries = {
    for secret in flatten([
      for app_name, paths in var.app_secret_paths : [
        for name, descriptor in {
          app_secret                 = paths.app_secret
          break_glass_admin_password = paths.break_glass_admin_password
          secondary_admin_password   = paths.secondary_admin_password
          password_secret            = paths.database_password
          } : {
          key    = "${app_name}/${name}"
          mount  = descriptor.mount
          path   = descriptor.path
          field  = descriptor.field
          length = 64
        }
      ]
    ]) : secret.key => secret
  }

  # One KV v2 record per mount and path, written whole with every field generated for it.
  app_secret_records = {
    for key, secret in local.app_secret_entries : "${secret.mount}/${secret.path}" => secret...
  }

  app_secret_refs = {
    for app_name, paths in var.app_secret_paths : app_name => {
      app_secret                 = paths.app_secret
      break_glass_admin_password = paths.break_glass_admin_password
      secondary_admin_password   = paths.secondary_admin_password
      password_secret            = paths.database_password
    }
  }

  storage_datasets = {
    for entry in flatten([
      for app_name, host in var.apps_hosts : [
        for name, data in host.data_mounts : {
          key               = "${app_name}/${name}"
          app               = app_name
          name              = name
          node              = host.node_name
          pool              = data.pool
          dataset           = data.dataset
          mountpoint        = data.host_path
          quota             = data.quota
          properties        = data.properties
          snapshot_template = data.snapshot_template
          replicated        = data.replicated
        }
      ]
      ]) : entry.key => {
      app               = entry.app
      name              = entry.name
      node              = entry.node
      pool              = entry.pool
      dataset           = entry.dataset
      mountpoint        = entry.mountpoint
      quota             = entry.quota
      properties        = entry.properties
      snapshot_template = entry.snapshot_template
      replicated        = entry.replicated
    }
  }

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
        storage_mounts     = local.app_mount_points[name]
        secret_paths       = try(local.app_secret_refs[name], {})
      }
    }
    storage_datasets = local.storage_datasets
    nodes            = { for name, node in var.nodes : name => node if contains([for host in values(var.apps_hosts) : host.node_name], name) }
    domain           = var.domain
    apps_catalog     = var.apps_catalog
    constants = {
      syslog_port_map = var.syslog_port_map
    }
    # Platform caches for packages and container images.
    cache_proxy_urls = { apt_cache = var.apt_cache_urls, registry = var.registry_urls }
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
