mock_provider "proxmox" {}
mock_provider "aws" {}

variables {
  nexus_hosts = {
    nexus = {
      vm_id            = 700100
      node_name        = "node-a"
      template_file_id = "templates:vztmpl/debian.tar.zst"
      datastore_id     = "guest-storage"
      bridge           = "vmbr0"
      vlan_id          = 4001
      mac_address      = "02:00:00:00:00:01"
      ingress_rules = [
        { protocol = "tcp", port = 8081, source_cidr = "192.0.2.0/24" },
      ]
      egress_rules = [
        { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
        { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
      ]
      blob_store = {
        pool      = "example-pool"
        dataset   = "test/nexus-data"
        host_path = "/example-pool/test/nexus-data"
      }
    }
  }
  nodes            = { "node-a" = { role = "apps" }, "unrelated-node" = { role = "other" } }
  domain           = "example.test"
  inventory_bucket = "example-inventory"
  inventory_key    = "apps/biz/nexus/inventory.json"
}

run "nexus_guest_uses_private_identity_and_fixed_capacity" {
  command = apply

  assert {
    condition = (
      proxmox_virtual_environment_container.nexus["nexus"].unprivileged &&
      !proxmox_virtual_environment_container.nexus["nexus"].protection &&
      proxmox_virtual_environment_container.nexus["nexus"].cpu[0].cores == 4 &&
      proxmox_virtual_environment_container.nexus["nexus"].memory[0].dedicated == 8192 &&
      proxmox_virtual_environment_container.nexus["nexus"].disk[0].size == 16 &&
      proxmox_virtual_environment_container.nexus["nexus"].initialization[0].hostname == "nexus-700100" &&
      proxmox_virtual_environment_container.nexus["nexus"].initialization[0].ip_config[0].ipv4[0].address == "dhcp" &&
      proxmox_virtual_environment_firewall_options.nexus["nexus"].input_policy == "DROP" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[0].dport == "8081" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[0].source == "192.0.2.0/24" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].proto == "udp" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].dest == "192.0.2.53/32" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[2].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[2].proto == "tcp"
    )
    error_message = "Nexus must be an unprivileged DHCP guest with the assigned capacity and client-scoped HTTPS/API firewall."
  }

  assert {
    condition = (
      output.ansible_inventory.containers["nexus-700100"].fqdn == "nexus-700100.example.test" &&
      output.ansible_inventory.containers["nexus-700100"].ansible_pct_vmid == 700100 &&
      output.ansible_inventory.containers["nexus-700100"].tags == ["nexus", "package-cache"] &&
      output.ansible_inventory.containers["nexus-700100"].storage_mounts[0].volume == "/example-pool/test/nexus-data" &&
      output.ansible_inventory.containers["nexus-700100"].storage_mounts[0].path == "/var/nexus/blobs" &&
      !output.ansible_inventory.containers["nexus-700100"].storage_mounts[0].backup &&
      output.ansible_inventory.storage_datasets["nexus/blob_store"].quota == "100G" &&
      output.ansible_inventory.nodes == { "node-a" = { role = "apps" } } &&
      aws_s3_object.inventory.key == "apps/biz/nexus/inventory.json"
    )
    error_message = "Inventory must publish the generated identity, one 100 GiB blob mount without backup, and only the assigned parent node."
  }
}
