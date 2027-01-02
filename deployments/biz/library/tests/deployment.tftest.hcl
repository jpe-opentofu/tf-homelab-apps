mock_provider "proxmox" {}
mock_provider "aws" {
  mock_data "aws_s3_object" {
    defaults = {
      body = <<-JSON
        {
          "domain": "example.test",
          "nodes": { "node-a": { "role": "apps" } },
          "isolated_networks": { "example": { "vlan": 4001 } },
          "library_deployment": {
            "hosts": {
              "nomad": {
                "vm_id": 700100,
                "node_name": "node-a",
                "template_file_id": "templates:vztmpl/debian.tar.zst",
                "datastore_id": "guest-storage",
                "bridge": "vmbr0",
                "mac_address": "00:00:5e:00:53:01",
                "egress_rules": [
                  { "protocol": "udp", "port": 53, "dest_cidr": "192.0.2.53/32" },
                  { "protocol": "tcp", "port": 53, "dest_cidr": "192.0.2.53/32" }
                ],
                "data_datastore_id": "library-storage"
              },
              "forgejo": {
                "vm_id": 700200,
                "node_name": "node-a",
                "template_file_id": "templates:vztmpl/debian.tar.zst",
                "datastore_id": "guest-storage",
                "bridge": "vmbr0",
                "mac_address": "00:00:5e:00:53:02",
                "egress_rules": [
                  { "protocol": "udp", "port": 53, "dest_cidr": "192.0.2.53/32" },
                  { "protocol": "tcp", "port": 53, "dest_cidr": "192.0.2.53/32" }
                ],
                "data_datastore_id": "library-storage"
              }
            },
            "ingress": [
              {
                "name": "nomad-library", "host": "nomad", "hostname": "nomad-library", "group": "biz",
                "port": 8080, "source_cidrs": ["192.0.2.53/32"], "sso": false
              },
              {
                "name": "forgejo", "host": "forgejo", "hostname": "forgejo", "group": "biz",
                "port": 3000, "source_cidrs": ["192.0.2.53/32"], "sso": false
              }
            ]
          }
        }
      JSON
    }
  }
}
mock_provider "vault" {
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
  proxmox_kv_mount           = "example-kv"
  proxmox_secret_path        = "example/proxmox"
  object_storage_kv_mount    = "example-kv"
  object_storage_secret_path = "example/object-storage"
  inventory_bucket           = "example-inventory"
  inventory_key              = "apps/biz/library/inventory.json"
  deployment_bucket          = "example-desired-state"
  deployment_key             = "desired-state.json"
  deployment_section         = "library_deployment"
  network_key                = "example"
}

run "private_assignment_sets_dns_sizing_and_storage_contract" {
  command = plan

  assert {
    condition = (
      local.guests["nomad"].vlan_id == 4001 &&
      local.guests["forgejo"].vlan_id == 4001 &&
      module.biz_guests.ansible_inventory.containers["nomad-700100"].fqdn == "nomad-700100.example.test" &&
      module.biz_guests.ansible_inventory.containers["forgejo-700200"].fqdn == "forgejo-700200.example.test" &&
      module.biz_guests.ansible_inventory.ingress[0].hostname == "nomad-library" &&
      module.biz_guests.ansible_inventory.ingress[0].ip == "nomad-700100.example.test" &&
      module.biz_guests.ansible_inventory.ingress[1].hostname == "forgejo" &&
      module.biz_guests.ansible_inventory.ingress[1].ip == "forgejo-700200.example.test" &&
      length(module.biz_guests.ansible_inventory.nodes) == 1 &&
      module.biz_guests.ansible_inventory.nodes["node-a"].role == "apps"
    )
    error_message = "The private library assignment must publish both guests' VLANs, generated DNS identities and routes, and only their parent node."
  }
}

run "reject_section_without_both_guests" {
  command = plan

  override_data {
    target = data.aws_s3_object.deployment
    values = {
      body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {\"example\": {\"vlan\": 4001}}, \"library_deployment\": {\"hosts\": {\"nomad\": {}}}}"
    }
  }

  expect_failures = [data.aws_s3_object.deployment]
}
