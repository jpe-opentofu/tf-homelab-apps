mock_provider "proxmox" {}
mock_provider "aws" {
  mock_data "aws_s3_object" {
    defaults = {
      body = <<-JSON
        {
          "cache_proxy_urls": { "apt_cache": ["http://cache-a.example.test:3142"] },
          "constants": {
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
# A plain-HTTP record endpoint; mock_data also mocks ephemeral reads.
mock_provider "vault" {
  mock_data "vault_kv_secret_v2" {
    defaults = {
      data = {
        PROXMOX_VE_ENDPOINT  = "http://pve.example.test:8006/"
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

# Provider credentials are never sent to a plain-HTTP endpoint.
run "reject_plain_http_endpoint" {
  command = plan
  override_data {
    target = data.aws_s3_object.deployment
    values = {
      body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {\"example\": {\"vlan\": 100, \"cidr\": \"192.0.2.0/24\"}}, \"apps_catalog\": {\"version\": 1, \"apps\": {}, \"dependencies\": {}}, \"example_apps\": {\"hosts\": {}}}"
    }
  }
  expect_failures = [ephemeral.vault_kv_secret_v2.proxmox]
}
