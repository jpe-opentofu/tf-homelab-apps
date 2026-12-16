mock_provider "proxmox" {}
mock_provider "aws" {}

variables {
  proxmox_endpoint   = "https://hypervisor.example.test:8006/"
  inventory_endpoint = "https://objects.example.test"
  inventory_region   = "us-east-1"
  inventory_bucket   = "example-inventory"
  inventory_key      = "apps/biz/docker/inventory.json"
  domain             = "example.test"
  nodes              = { "node-a" = { role = "apps" }, "unrelated-node" = { role = "other" } }
  apps_hosts = {
    apps = {
      vm_id            = 700100
      node_name        = "node-a"
      template_file_id = "templates:vztmpl/debian.tar.zst"
      datastore_id     = "guest-storage"
      bridge           = "vmbr0"
      vlan_id          = 123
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
    proxmox_virtual_environment_container.apps["apps"].disk[0].datastore_id == "guest-storage")
    error_message = "Only the assigned rebuildable DHCP Docker guest and its storage may be provisioned, with generated identity."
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

run "reject_missing_parent_node" {
  command = plan
  variables { nodes = {} }
  expect_failures = [proxmox_virtual_environment_container.apps]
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

run "reject_endpoint_with_api_path" {
  command = plan
  variables { proxmox_endpoint = "https://hypervisor.example.test:8006/api2/json" }
  expect_failures = [var.proxmox_endpoint]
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
