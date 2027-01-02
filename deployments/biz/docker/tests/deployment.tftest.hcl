mock_provider "proxmox" {}
mock_provider "aws" {
  mock_data "aws_s3_object" {
    defaults = {
      # One body serves the desired state and the platform inventory.
      body = <<-JSON
        {
          "domain": "example.test",
          "apps_catalog": { "version": 1, "dependencies": {}, "apps": { "twenty": { "area": "biz", "enabled": true, "role": "twenty", "host_group": "twenty", "infrastructure": ["biz_docker"], "dependencies": [] } } },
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
          },
          "containers": {
            "registry-a": { "fqdn": "registry-a.example.test", "tags": ["container", "registry"] },
            "other": { "fqdn": "other.example.test", "tags": ["container"] }
          },
          "constants": {
            "service_ports": { "zot_web": 5000 },
            "syslog_port_map": {
              "linux": { "standard": 10517, "high": 11517 },
              "unifi": { "standard": 10514, "high": 11514 }
            }
          }
        }
      JSON
    }
  }
}
mock_provider "random" {}
mock_provider "vault" {
  # mock_data also mocks ephemeral reads of the same type.
  mock_data "vault_kv_secret_v2" {
    defaults = {
      data = {
        PROXMOX_VE_ENDPOINT  = "https://pve.example.test:8006/"
        PROXMOX_VE_API_TOKEN = "example-api-token"
        S3_ENDPOINT          = "https://s3.example.test"
        S3_REGION            = "example-region"
        S3_ACCESS_KEY_ID     = "example-access-key"
        S3_SECRET_ACCESS_KEY = "example-secret-key"
      }
    }
  }
}

variables {
  inventory_bucket       = "example-inventory"
  inventory_key          = "apps/biz/docker/inventory.json"
  platform_inventory_key = "platform/inventory.json"
  deployment_bucket      = "example-desired-state"
  deployment_key         = "desired-state.json"
  deployment_section     = "example_apps"
  network_key            = "example"

  proxmox_kv_mount           = "example-kv"
  proxmox_secret_path        = "example/proxmox"
  object_storage_kv_mount    = "example-kv"
  object_storage_secret_path = "example/object-storage"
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
  assert {
    condition     = module.biz_docker.ansible_inventory.constants.syslog_port_map.linux.standard == 10517
    error_message = "Published inventory must carry the platform's standard Linux syslog frontend port."
  }
  assert {
    condition     = module.biz_docker.ansible_inventory.cache_proxy_urls.registry == tolist(["http://registry-a.example.test:5000"])
    error_message = "Published inventory must carry only the platform guests tagged registry as registry cache URLs."
  }
}

run "reject_platform_inventory_without_linux_family" {
  command = plan
  override_data {
    target = data.aws_s3_object.platform_inventory
    values = {
      body = "{\"constants\": {\"syslog_port_map\": {\"unifi\": {\"standard\": 10514}}}}"
    }
  }
  expect_failures = [data.aws_s3_object.platform_inventory]
}

run "reject_registry_guest_without_its_port" {
  command = plan
  override_data {
    target = data.aws_s3_object.platform_inventory
    values = {
      body = "{\"containers\": {\"registry-a\": {\"fqdn\": \"registry-a.example.test\", \"tags\": [\"registry\"]}}, \"constants\": {\"syslog_port_map\": {\"linux\": {\"standard\": 10517}}}}"
    }
  }
  expect_failures = [data.aws_s3_object.platform_inventory]
}

run "reject_registry_guest_with_an_invalid_port" {
  command = plan
  override_data {
    target = data.aws_s3_object.platform_inventory
    values = {
      body = "{\"containers\": {\"registry-a\": {\"fqdn\": \"registry-a.example.test\", \"tags\": [\"registry\"]}}, \"constants\": {\"service_ports\": {\"zot_web\": \"invalid\"}, \"syslog_port_map\": {\"linux\": {\"standard\": 10517}}}}"
    }
  }
  expect_failures = [data.aws_s3_object.platform_inventory]
}

# A desired state without this deployment's section must fail the plan, never
# plan the removal of every guest.
run "reject_deployment_without_this_section" {
  command = plan
  override_data {
    target = data.aws_s3_object.deployment
    values = {
      body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {\"example\": {\"vlan\": 4001}}, \"apps_catalog\": {\"version\": 1, \"apps\": {}, \"dependencies\": {}}}"
    }
  }
  expect_failures = [data.aws_s3_object.deployment]
}

run "reject_null_vlan" {
  command = plan
  override_data {
    target = data.aws_s3_object.deployment
    values = {
      body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {\"example\": {\"vlan\": null}}, \"apps_catalog\": {\"version\": 1, \"apps\": {}, \"dependencies\": {}}, \"example_apps\": {\"hosts\": {}}}"
    }
  }
  expect_failures = [data.aws_s3_object.deployment]
}
