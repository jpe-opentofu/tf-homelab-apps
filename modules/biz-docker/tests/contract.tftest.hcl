mock_provider "proxmox" {}
mock_provider "aws" {}
mock_provider "random" {}
mock_provider "vault" {}

variables {
  inventory_bucket = "example-inventory"
  inventory_key    = "apps/biz/docker/inventory.json"
  syslog_port_map = {
    linux = { standard = 10517 }
    unifi = { standard = 10514 }
  }
  domain = "example.test"
  nodes  = { "node-a" = { role = "apps" }, "unrelated-node" = { role = "other" } }
  apps_hosts = {
    apps = {
      vm_id            = 700100
      node_name        = "node-a"
      template_file_id = "templates:vztmpl/debian.tar.zst"
      datastore_id     = "guest-storage"
      bridge           = "vmbr0"
      mac_address      = "02:00:00:00:00:01"
      tags             = ["twenty"]
      cpu_cores        = 2
      memory_mb        = 4096
      swap_mb          = 1024
      disk_gb          = 32
    }
  }
  apps_catalog = {
    version = 1
    apps = {
      twenty = {
        area           = "biz", enabled = true, role = "twenty", host_group = "twenty",
        infrastructure = ["biz_docker"], dependencies = []
      }
    }
    dependencies = {}
  }
  ingress = [{ name = "twenty", host = "apps", hostname = "crm", group = "biz", port = 3000, sso = true, public = false, source_cidrs = ["192.0.2.0/24"] }]
}

run "assigned_guest_inventory_and_firewall" {
  command = apply
  assert {
    condition = (length(proxmox_virtual_environment_container.apps) == 1 &&
      proxmox_virtual_environment_container.apps["apps"].initialization[0].hostname == "apps-700100" &&
      proxmox_virtual_environment_container.apps["apps"].initialization[0].ip_config[0].ipv4[0].address == "dhcp" &&
      proxmox_virtual_environment_container.apps["apps"].unprivileged &&
      !proxmox_virtual_environment_container.apps["apps"].protection &&
      proxmox_virtual_environment_container.apps["apps"].features[0].nesting &&
      !coalesce(proxmox_virtual_environment_container.apps["apps"].features[0].keyctl, false) &&
      !coalesce(proxmox_virtual_environment_container.apps["apps"].features[0].fuse, false) &&
      proxmox_virtual_environment_container.apps["apps"].cpu[0].limit == 2 &&
      proxmox_virtual_environment_container.apps["apps"].cpu[0].units == 100 &&
    proxmox_virtual_environment_container.apps["apps"].disk[0].datastore_id == "guest-storage")
    error_message = "Only the assigned rebuildable DHCP Docker guest and its storage may be provisioned, with generated identity and API-token-settable features."
  }
  assert {
    condition = (proxmox_virtual_environment_firewall_options.apps["apps"].dhcp &&
      proxmox_virtual_environment_firewall_options.apps["apps"].input_policy == "DROP" &&
      proxmox_virtual_environment_firewall_rules.apps["apps"].rule[0].source == var.ingress[0].source_cidrs[0] &&
    proxmox_virtual_environment_firewall_rules.apps["apps"].rule[0].dport == tostring(var.ingress[0].port))
    error_message = "Guest firewall must allow DHCP and derive source-scoped access from the ingress declaration."
  }
  assert {
    condition = (output.ansible_inventory.containers["apps-700100"].ip == "apps-700100.example.test" &&
      output.ansible_inventory.containers["apps-700100"].hostname == "apps-700100" &&
      output.ansible_inventory.containers["apps-700100"].ansible_connection == "community.proxmox.proxmox_pct_remote" &&
      output.ansible_inventory.containers["apps-700100"].proxmox_vmid == 700100 &&
      length(output.ansible_inventory.nodes) == 1 &&
      jsonencode(output.ansible_inventory.apps_catalog) == jsonencode(var.apps_catalog) &&
      output.ansible_inventory.ingress[0].ip == "apps-700100.example.test" &&
      output.ansible_inventory.ingress[0].name == "twenty" &&
      output.ansible_inventory.ingress[0].hostname == "crm" &&
      output.ansible_inventory.ingress[0].sso &&
      !output.ansible_inventory.ingress[0].public &&
    aws_s3_object.inventory.key == "apps/biz/docker/inventory.json")
    error_message = "Published inventory must preserve the catalog and pct/DNS contract and exclude unrelated nodes."
  }
  assert {
    condition = alltrue([
      for name, host in var.apps_hosts : (
        output.ansible_inventory.containers["${name}-${host.vm_id}"].cpu_cores == proxmox_virtual_environment_container.apps[name].cpu[0].cores &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].memory_mb == proxmox_virtual_environment_container.apps[name].memory[0].dedicated &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].disk_gb == proxmox_virtual_environment_container.apps[name].disk[0].size &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].datastore == proxmox_virtual_environment_container.apps[name].disk[0].datastore_id
      )
    ])
    error_message = "Inventory must publish each guest's CPU, memory, root disk size, and datastore from its resource."
  }
}

run "unchanged_named_guest_plan" {
  command = plan
  assert {
    condition = (output.ansible_inventory.containers["apps-700100"].hostname == "apps-700100" &&
      output.ansible_inventory.containers["apps-700100"].vmid == 700100 &&
    !proxmox_virtual_environment_container.apps["apps"].protection)
    error_message = "The same private inputs must preserve the named guest's identity without protection."
  }
}

run "twenty_persistent_data_and_openbao_secrets" {
  command = plan

  variables {
    apps_hosts = {
      twenty = {
        vm_id            = 700200
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        mac_address      = "02:00:00:00:00:01"
        tags             = ["twenty"]
        cpu_cores        = 2
        memory_mb        = 2048
        swap_mb          = 512
        disk_gb          = 32
        data_mounts = {
          persistent = {
            pool              = "example-pool"
            dataset           = "test/twenty-data"
            host_path         = "/example-pool/test/twenty-data"
            quota             = "50G"
            properties        = { "com.sun:auto-snapshot" = "true" }
            snapshot_template = "critical"
            replicated        = true
            mount_points = {
              local_storage = { source_path = "storage", path = "/var/lib/twenty/storage" }
              valkey_aof    = { source_path = "valkey", path = "/var/lib/valkey" }
              compose       = { source_path = "compose", path = "/opt/twenty" }
            }
          }
        }
      }
    }
    ingress = []
    app_secret_paths = {
      twenty = {
        app_secret                 = { mount = "apps", path = "test/twenty/main", field = "APP_SECRET" }
        break_glass_admin_password = { mount = "apps", path = "test/twenty/main", field = "break_glass_admin_password" }
        secondary_admin_password   = { mount = "apps", path = "test/twenty/main", field = "secondary_admin_password" }
        database_password          = { mount = "apps", path = "test/twenty/database", field = "password" }
      }
    }
    apps_catalog = {
      version = 1
      apps = {
        twenty = {
          area           = "biz"
          enabled        = true
          role           = "twenty"
          host_group     = "twenty"
          infrastructure = ["biz_docker"]
          dependencies   = []
          hostname_label = "synthetic-crm"
          auth = {
            provider     = "synthetic-auth"
            policy       = "synthetic-ui"
            bypass_paths = ["/api", "/healthz"]
          }
          monitoring = {
            probe = { path = "/healthz", expect_status = 200 }
          }
        }
      }
      dependencies = {}
      areas = {
        biz = {
          opentofu = { repo = "synthetic-opentofu", root = "deployments/synthetic/docker" }
          ansible  = { repo = "synthetic-ansible" }
        }
      }
      database_consumers = [{
        name             = "twenty"
        cluster          = "postgres-test"
        source_area      = "test"
        password_secret  = { service = "postgres", instance = "synthetic-twenty", access = "rw", kind = "database_password" }
        extensions       = ["citext"]
        connection_limit = 20
      }]
    }
  }

  assert {
    condition = (
      proxmox_virtual_environment_container.apps["twenty"].memory[0].dedicated == 2048 &&
      proxmox_virtual_environment_container.apps["twenty"].memory[0].swap == 512 &&
      length(proxmox_virtual_environment_container.apps["twenty"].mount_point) == 0 &&
      length(output.ansible_inventory.containers["twenty-700200"].storage_mounts) == 3 &&
      alltrue([for mount in output.ansible_inventory.containers["twenty-700200"].storage_mounts : !mount.backup]) &&
      anytrue([for mount in output.ansible_inventory.containers["twenty-700200"].storage_mounts : mount.path == "/var/lib/valkey" && mount.volume == "/example-pool/test/twenty-data/valkey"])
    )
    error_message = "Twenty must start at 2048 MiB plus standard swap, leave Proxmox mount points unmanaged, and publish three host-directory mounts with backups disabled by default."
  }

  assert {
    condition = (
      length(aws_s3_object.inventory.content) > 0 &&
      output.ansible_inventory.storage_datasets["twenty/persistent"].dataset == "test/twenty-data" &&
      output.ansible_inventory.storage_datasets["twenty/persistent"].snapshot_template == "critical" &&
      output.ansible_inventory.storage_datasets["twenty/persistent"].replicated &&
      jsonencode(output.ansible_inventory.apps_catalog.database_consumers) == jsonencode(var.apps_catalog.database_consumers) &&
      output.ansible_inventory.apps_catalog.database_consumers[0].extensions[0] == "citext" &&
      output.ansible_inventory.apps_catalog.database_consumers[0].connection_limit == 20 &&
      output.ansible_inventory.apps_catalog.apps.twenty.hostname_label == "synthetic-crm" &&
      output.ansible_inventory.apps_catalog.apps.twenty.auth.provider == "synthetic-auth" &&
      output.ansible_inventory.apps_catalog.apps.twenty.auth.bypass_paths[1] == "/healthz" &&
      output.ansible_inventory.apps_catalog.apps.twenty.monitoring.probe.expect_status == 200 &&
      output.ansible_inventory.apps_catalog.areas.biz.opentofu.repo == "synthetic-opentofu" &&
      output.ansible_inventory.apps_catalog.areas.biz.ansible.repo == "synthetic-ansible" &&
      output.ansible_inventory.containers["twenty-700200"].secret_paths.password_secret.path == "test/twenty/database" &&
      !can(output.ansible_inventory.containers["twenty-700200"].secret_paths.password_secret.value)
    )
    error_message = "Inventory must publish the dataset/replication contract and secret references without any generated secret value."
  }

  assert {
    condition = (
      length(random_password.app) == 4 &&
      random_password.app["twenty/app_secret"].length == 64 &&
      !random_password.app["twenty/app_secret"].special &&
      length(vault_kv_secret_v2.app) == 2 &&
      length(local.app_secret_records["apps/test/twenty/main"]) == 3 &&
      vault_kv_secret_v2.app["apps/test/twenty/main"].name == "test/twenty/main" &&
      vault_kv_secret_v2.app["apps/test/twenty/database"].mount == "apps" &&
      vault_kv_secret_v2.app["apps/test/twenty/database"].name == "test/twenty/database" &&
      vault_kv_secret_v2.app["apps/test/twenty/main"].disable_read &&
      vault_kv_secret_v2.app["apps/test/twenty/database"].data_json_wo_version > 0 &&
      vault_kv_secret_v2.app["apps/test/twenty/main"].data_json_wo_version != vault_kv_secret_v2.app["apps/test/twenty/database"].data_json_wo_version
    )
    error_message = "All four credentials must be generated and written to their configured OpenBao KV v2 fields."
  }
}

run "reject_missing_parent_node" {
  command = plan
  variables { nodes = {} }
  expect_failures = [proxmox_virtual_environment_container.apps]
}

run "app_without_shared_database_names_its_own_secrets" {
  command = plan
  variables {
    app_secret_paths = {
      apps = {
        own_database_password = { mount = "apps", path = "test/apps/database", field = "password" }
      }
    }
  }
  assert {
    condition = (
      random_password.app["apps/own_database_password"].length == 64 &&
      one([for guest in values(output.ansible_inventory.containers) : guest.secret_paths.own_database_password.path]) == "test/apps/database"
    )
    error_message = "An app without a shared database must get its declared secrets generated and published by reference."
  }
}

run "reject_shared_database_secret_without_consumer" {
  command = plan
  variables {
    app_secret_paths = {
      apps = {
        database_password = { mount = "apps", path = "test/apps/database", field = "password" }
      }
    }
  }
  expect_failures = [var.app_secret_paths]
}

run "reject_secret_field_collision" {
  command = plan
  variables {
    app_secret_paths = {
      apps = {
        app_secret                 = { mount = "apps", path = "test/shared", field = "APP_SECRET" }
        break_glass_admin_password = { mount = "apps", path = "test/apps/break-glass", field = "password" }
        secondary_admin_password   = { mount = "apps", path = "test/apps/secondary", field = "password" }
        database_password          = { mount = "apps", path = "test/shared", field = "APP_SECRET" }
      }
    }
    apps_catalog = {
      version = 1
      apps = {
        apps = {
          area           = "test"
          enabled        = true
          role           = "apps"
          host_group     = "twenty"
          infrastructure = ["biz_docker"]
          dependencies   = []
        }
      }
      dependencies = {}
      database_consumers = [{
        name            = "apps"
        cluster         = "postgres-test"
        source_area     = "test"
        password_secret = { service = "postgres", instance = "synthetic-apps", access = "rw", kind = "database_password" }
      }]
    }
  }
  expect_failures = [var.app_secret_paths]
}

run "explicit_provider_route_options_remain_supported" {
  command = plan
  variables {
    ingress = [{
      name = "provider-api", host = "apps", hostname = "api", group = "biz", port = 3001,
      sso  = false, public = true, source_cidrs = ["192.0.2.0/24"]
    }]
  }
  assert {
    condition = (output.ansible_inventory.ingress[0].public &&
      !output.ansible_inventory.ingress[0].sso &&
    proxmox_virtual_environment_firewall_rules.apps["apps"].rule[0].dport == "3001")
    error_message = "Generic provider routes must preserve their explicit exposure/authentication choices and derived guest port."
  }
}

run "reject_monolith_inventory_key" {
  command = plan
  variables { inventory_key = "ansible/inventory.json" }
  expect_failures = [var.inventory_key]
}

run "reject_foreign_ingress_backend" {
  command = plan
  variables {
    ingress = [{ name = "foreign", host = "not-owned", hostname = "foreign", group = "biz", port = 3000, sso = true, source_cidrs = ["192.0.2.0/24"] }]
  }
  expect_failures = [aws_s3_object.inventory]
}

run "reject_unpublished_group" {
  command = plan
  variables {
    apps_catalog = {
      version = 1
      apps = { twenty = {
        area           = "biz", enabled = true, role = "twenty", host_group = "missing",
        infrastructure = ["biz_docker"], dependencies = []
      } }
      dependencies = {}
    }
  }
  expect_failures = [aws_s3_object.inventory]
}

run "reject_unknown_catalog_dependency" {
  command = plan
  variables {
    apps_catalog = {
      version = 1
      apps = { twenty = {
        area           = "biz", enabled = true, role = "twenty", host_group = "twenty",
        infrastructure = ["biz_docker"], dependencies = ["missing"]
      } }
      dependencies = {}
    }
  }
  expect_failures = [var.apps_catalog]
}

run "reject_ingress_without_sources" {
  command = plan
  variables {
    ingress = [{ name = "twenty", host = "apps", hostname = "crm", group = "biz", port = 3000, sso = false, source_cidrs = [] }]
  }
  expect_failures = [var.ingress]
}

run "reviewed_empty_assignment_can_decommission" {
  command = plan
  variables {
    apps_hosts   = {}
    apps_catalog = { version = 1, apps = {}, dependencies = {} }
    ingress      = []
  }
  assert {
    condition     = length(proxmox_virtual_environment_container.apps) == 0 && length(output.ansible_inventory.containers) == 0
    error_message = "An explicit empty assignment must permit a reviewed decommission without an additional allowlist."
  }
}

run "reject_out_of_range_syslog_port" {
  command = plan
  variables {
    syslog_port_map = { linux = { standard = 10517.5 } }
  }
  expect_failures = [var.syslog_port_map]
}

# A zero CPU limit means unlimited to Proxmox, so validation rejects it.
run "reject_unlimited_cpu" {
  command = plan
  variables {
    apps_hosts = {
      apps = {
        vm_id            = 700100
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        mac_address      = "02:00:00:00:00:01"
        tags             = ["twenty"]
        cpu_cores        = 2
        cpu_limit        = 0
        memory_mb        = 4096
        swap_mb          = 1024
        disk_gb          = 32
      }
    }
  }
  expect_failures = [var.apps_hosts]
}

run "declared_egress_becomes_outbound_allows" {
  command = plan
  variables {
    apps_hosts = {
      apps = {
        vm_id            = 700100
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        mac_address      = "02:00:00:00:00:01"
        tags             = ["twenty"]
        cpu_cores        = 2
        disk_gb          = 32
        egress_rules     = [{ protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" }]
        https_egress     = true
      }
    }
  }
  assert {
    condition = [for r in proxmox_virtual_environment_firewall_rules.apps["apps"].rule : [r.action, r.proto, r.dport, coalesce(r.dest, "any")] if r.type == "out"] == [
      ["ACCEPT", "udp", "53", "192.0.2.53/32"],
      ["DROP", "tcp", "443", "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"],
      ["ACCEPT", "tcp", "443", "any"]
    ]
    error_message = "Each declared egress rule must become exactly one outbound allow to its destination, and https_egress an allow for TCP 443 to public addresses only."
  }
  assert {
    condition     = proxmox_virtual_environment_firewall_options.apps["apps"].output_policy == "DROP"
    error_message = "Outbound traffic that no rule declares must be dropped."
  }
}

run "reject_egress_to_every_address" {
  command = plan
  variables {
    apps_hosts = {
      apps = {
        vm_id            = 700100
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        mac_address      = "02:00:00:00:00:01"
        tags             = ["twenty"]
        cpu_cores        = 2
        disk_gb          = 32
        egress_rules     = [{ protocol = "tcp", port = 443, dest_cidr = "0.0.0.0/0" }]
      }
    }
  }
  expect_failures = [var.apps_hosts]
}
