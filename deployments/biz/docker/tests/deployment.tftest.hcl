mock_provider "proxmox" {}
mock_provider "aws" {}
mock_provider "random" {}
mock_provider "vault" {}

variables {
  proxmox_endpoint   = "https://hypervisor.example.test:8006/"
  inventory_endpoint = "https://objects.example.test"
  inventory_region   = "us-east-1"
  inventory_bucket   = "example-inventory"
  inventory_key      = "apps/biz/docker/inventory.json"
  deployment_bucket  = "example-desired-state"
  deployment_key     = "desired-state.json"
  deployment_section = "example_apps"
  network_key        = "example"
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
}

override_data {
  target = data.aws_s3_object.deployment
  values = {
    body = <<-JSON
      {
        "domain": "example.test",
        "nodes": { "node-a": { "role": "apps" } },
        "isolated_networks": { "example": { "vlan": 4001, "cidr": "192.0.2.0/24" } },
        "example_apps": {
          "hosts": { "apps": {
            "vm_id": 700100, "node_name": "node-a",
            "template_file_id": "templates:vztmpl/debian.tar.zst",
            "datastore_id": "guest-storage", "bridge": "vmbr0",
            "mac_address": "02:00:00:00:00:01", "tags": ["twenty"],
            "cpu_cores": 2, "memory_mb": 4096, "swap_mb": 1024, "disk_gb": 32
          } },
          "ingress": [{ "name": "twenty", "host": "apps", "hostname": "crm", "group": "biz",
            "port": 3000, "sso": true, "public": false, "source_cidrs": ["192.0.2.0/24"] }]
        } } }
      }
    JSON
  }
}

run "guests_come_from_deployment_json" {
  command = plan
  assert {
    condition     = module.biz_docker.ansible_inventory.containers["apps-700100"].ip == "apps-700100.example.test"
    error_message = "The guest, domain, and node must come from deployment.json."
  }
  assert {
    condition     = local.apps_hosts["apps"].vlan_id == 4001
    error_message = "Every guest must take the VLAN of the isolated network named by network_key."
  }
}

run "reject_endpoint_with_api_path" {
  command = plan
  variables { proxmox_endpoint = "https://hypervisor.example.test:8006/api2/json" }
  expect_failures = [var.proxmox_endpoint]
}
