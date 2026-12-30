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
      ingress_rules    = [{ protocol = "tcp", port = 9100, source_cidr = "203.0.113.0/24" }]
      egress_rules = [
        { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
        { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        { protocol = "udp", port = 123, dest_cidr = "198.51.100.10/32" },
      ]
      blob_store_datastore_id = "blob-storage"
    }
  }
  ingress = [{
    name = "nexus-package-cache", host = "nexus", hostname = "nexus-package-cache", group = "biz",
    port = 8081, source_cidrs = ["192.0.2.53/32"], sso = false
  }]
  nodes            = { "node-a" = { role = "apps" }, "unrelated-node" = { role = "other" } }
  domain           = "example.test"
  inventory_bucket = "example-inventory"
  inventory_key    = "ansible_inventory/nexus.json"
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
      proxmox_virtual_environment_container.nexus["nexus"].mount_point[0].volume == "blob-storage" &&
      proxmox_virtual_environment_container.nexus["nexus"].mount_point[0].size == "100G" &&
      proxmox_virtual_environment_container.nexus["nexus"].mount_point[0].path == "/var/nexus/blobs" &&
      !proxmox_virtual_environment_container.nexus["nexus"].mount_point[0].backup &&
      proxmox_virtual_environment_container.nexus["nexus"].initialization[0].hostname == "nexus-700100" &&
      proxmox_virtual_environment_container.nexus["nexus"].initialization[0].ip_config[0].ipv4[0].address == "dhcp" &&
      proxmox_virtual_environment_firewall_options.nexus["nexus"].input_policy == "DROP" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[0].dport == "8081" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[0].source == var.ingress[0].source_cidrs[0] &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].type == "in" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].dport == "9100" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[1].source == "203.0.113.0/24" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[2].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[2].proto == "udp" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[2].dest == "192.0.2.53/32" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[3].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[3].proto == "tcp" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[4].dport == "123" &&
      proxmox_virtual_environment_firewall_rules.nexus["nexus"].rule[4].dest == "198.51.100.10/32"
    )
    error_message = "Nexus must be an unprivileged DHCP guest with the assigned capacity and client-scoped HTTPS/API firewall."
  }

  assert {
    condition = (
      output.ansible_inventory.containers["nexus-700100"].fqdn == "nexus-700100.example.test" &&
      output.ansible_inventory.containers["nexus-700100"].ansible_pct_vmid == 700100 &&
      output.ansible_inventory.containers["nexus-700100"].tags == ["nexus", "package-cache"] &&
      output.ansible_inventory.ingress[0].name == "nexus-package-cache" &&
      output.ansible_inventory.ingress[0].hostname == "nexus-package-cache" &&
      startswith(output.ansible_inventory.ingress[0].ip, "nexus-") &&
      endswith(output.ansible_inventory.ingress[0].ip, ".${var.domain}") &&
      output.ansible_inventory.ingress[0].scheme == "http" &&
      output.ansible_inventory.nodes == { "node-a" = { role = "apps" } } &&
      aws_s3_object.guest_inventory.key == "ansible_inventory/nexus.json"
    )
    error_message = "Inventory must publish the generated identity and only the assigned parent node."
  }

  assert {
    condition = (
      output.ansible_inventory.containers["nexus-700100"].cpu_cores == proxmox_virtual_environment_container.nexus["nexus"].cpu[0].cores &&
      output.ansible_inventory.containers["nexus-700100"].memory_mb == proxmox_virtual_environment_container.nexus["nexus"].memory[0].dedicated &&
      output.ansible_inventory.containers["nexus-700100"].disk_gb == proxmox_virtual_environment_container.nexus["nexus"].disk[0].size &&
      output.ansible_inventory.containers["nexus-700100"].datastore == proxmox_virtual_environment_container.nexus["nexus"].disk[0].datastore_id
    )
    error_message = "Inventory must publish each guest's CPU, memory, root disk size, and datastore from its resource."
  }
}

run "ingress_rules_reject_the_application_port" {
  command = plan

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
        ingress_rules    = [{ protocol = "tcp", port = 8081, source_cidr = "203.0.113.0/24" }]
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        ]
        blob_store_datastore_id = "blob-storage"
      }
    }
  }

  expect_failures = [var.nexus_hosts]
}

run "egress_rules_reject_https" {
  command = plan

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
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 443, dest_cidr = "198.51.100.10/32" },
        ]
        blob_store_datastore_id = "blob-storage"
      }
    }
  }

  expect_failures = [var.nexus_hosts]
}

run "egress_rules_require_udp_dns" {
  command = plan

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
        egress_rules = [
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "udp", port = 123, dest_cidr = "198.51.100.10/32" },
        ]
        blob_store_datastore_id = "blob-storage"
      }
    }
  }

  expect_failures = [var.nexus_hosts]
}
