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
}

# A deployment.json without this deployment's section must fail the plan, never
# plan the removal of every guest.
override_data {
  target = data.aws_s3_object.deployment
  values = {
    body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {}}"
  }
}

run "reject_deployment_without_this_section" {
  command         = plan
  expect_failures = [data.aws_s3_object.deployment]
}

run "reject_null_vlan" {
  command = plan
  override_data {
    target = data.aws_s3_object.deployment
    values = {
      body = "{\"domain\": \"example.test\", \"nodes\": {}, \"isolated_networks\": {\"example\": {\"vlan\": null, \"cidr\": \"192.0.2.0/24\"}}, \"apps_catalog\": {\"version\": 1, \"apps\": {}, \"dependencies\": {}}, \"example_apps\": {\"hosts\": {}}}"
    }
  }
  expect_failures = [data.aws_s3_object.deployment]
}
