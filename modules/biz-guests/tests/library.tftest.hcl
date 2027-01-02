mock_provider "proxmox" {}
mock_provider "aws" {}

variables {
  guests = {
    nomad = {
      vm_id            = 700100
      node_name        = "node-a"
      template_file_id = "templates:vztmpl/debian.tar.zst"
      datastore_id     = "guest-storage"
      bridge           = "vmbr0"
      vlan_id          = 4001
      mac_address      = "00:00:5e:00:53:01"
      egress_rules = [
        { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
        { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
      ]
      data_datastore_id = "library-storage"
    }
    forgejo = {
      vm_id            = 700200
      node_name        = "node-a"
      template_file_id = "templates:vztmpl/debian.tar.zst"
      datastore_id     = "guest-storage"
      bridge           = "vmbr0"
      vlan_id          = 4001
      mac_address      = "00:00:5e:00:53:02"
      egress_rules = [
        { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
        { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
      ]
      data_datastore_id = "library-storage"
    }
  }
  ingress = [
    {
      name = "nomad-library", host = "nomad", hostname = "nomad-library", group = "biz",
      port = 8080, source_cidrs = ["192.0.2.53/32"], sso = false
    },
    {
      name = "forgejo", host = "forgejo", hostname = "forgejo", group = "biz",
      port = 3000, source_cidrs = ["192.0.2.53/32"], sso = false
    },
  ]
  nodes            = { "node-a" = { role = "apps" }, "unrelated-node" = { role = "other" } }
  domain           = "example.test"
  inventory_bucket = "example-inventory"
  inventory_key    = "apps/biz/library/inventory.json"
}

run "library_guests_are_closed_and_published" {
  command = apply

  assert {
    condition = alltrue([for guest in proxmox_virtual_environment_container.guest :
      guest.unprivileged && !guest.mount_point[0].backup && !guest.mount_point[0].replicate
    ])
    error_message = "Every library guest must be unprivileged, with its data disk left out of backups and replication."
  }

  assert {
    condition = (
      proxmox_virtual_environment_firewall_options.guest["nomad"].dhcp &&
      proxmox_virtual_environment_firewall_options.guest["nomad"].input_policy == "DROP" &&
      proxmox_virtual_environment_firewall_options.guest["nomad"].output_policy == "DROP" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[0].dport == "8080" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[0].source == "192.0.2.53/32" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[1].proto == "udp" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[1].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[1].dest == "192.0.2.53/32" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[2].proto == "tcp" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[2].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[3].action == "DROP" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[3].dport == "443" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[3].dest == "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[4].action == "ACCEPT" &&
      proxmox_virtual_environment_firewall_rules.guest["nomad"].rule[4].dport == "443"
    )
    error_message = "The nomad firewall must allow DHCP, the declared route sources, DNS resolver destinations, and HTTPS to public addresses only."
  }

  assert {
    condition = (
      proxmox_virtual_environment_firewall_options.guest["forgejo"].dhcp &&
      proxmox_virtual_environment_firewall_options.guest["forgejo"].input_policy == "DROP" &&
      proxmox_virtual_environment_firewall_options.guest["forgejo"].output_policy == "DROP" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[0].dport == "3000" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[0].source == "192.0.2.53/32" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[1].proto == "udp" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[1].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[2].proto == "tcp" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[2].dport == "53" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[3].action == "DROP" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[3].dport == "443" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[4].action == "ACCEPT" &&
      proxmox_virtual_environment_firewall_rules.guest["forgejo"].rule[4].dport == "443"
    )
    error_message = "The forgejo firewall must allow DHCP, the declared route sources, DNS resolver destinations, and HTTPS to public addresses only."
  }

  assert {
    condition = (
      output.ansible_inventory.containers["nomad-700100"].fqdn == "nomad-700100.example.test" &&
      output.ansible_inventory.containers["nomad-700100"].ansible_pct_vmid == 700100 &&
      output.ansible_inventory.containers["nomad-700100"].tags == ["nomad", "library"] &&
      output.ansible_inventory.containers["forgejo-700200"].fqdn == "forgejo-700200.example.test" &&
      output.ansible_inventory.containers["forgejo-700200"].ansible_pct_vmid == 700200 &&
      output.ansible_inventory.containers["forgejo-700200"].tags == ["forgejo", "library"] &&
      output.ansible_inventory.nodes == { "node-a" = { role = "apps" } } &&
      output.ansible_inventory.ingress[0].name == "nomad-library" &&
      output.ansible_inventory.ingress[0].ip == "nomad-700100.example.test" &&
      output.ansible_inventory.ingress[1].name == "forgejo" &&
      output.ansible_inventory.ingress[1].ip == "forgejo-700200.example.test" &&
      aws_s3_object.guest_inventory.key == "apps/biz/library/inventory.json"
    )
    error_message = "Inventory must publish both generated identities, their routes, and only the assigned parent node."
  }

  assert {
    condition = alltrue([
      for name, host in var.guests : (
        output.ansible_inventory.containers["${name}-${host.vm_id}"].cpu_cores == proxmox_virtual_environment_container.guest[name].cpu[0].cores &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].memory_mb == proxmox_virtual_environment_container.guest[name].memory[0].dedicated &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].disk_gb == proxmox_virtual_environment_container.guest[name].disk[0].size &&
        output.ansible_inventory.containers["${name}-${host.vm_id}"].datastore == proxmox_virtual_environment_container.guest[name].disk[0].datastore_id
      )
    ])
    error_message = "Inventory must publish each guest's CPU, memory, root disk size, and datastore from its resource."
  }
}

run "reject_guest_outside_the_assignment" {
  command = plan

  variables {
    guests = {
      nomad = {
        vm_id            = 700100
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        vlan_id          = 4001
        mac_address      = "00:00:5e:00:53:01"
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        ]
        data_datastore_id = "library-storage"
      }
      other = {
        vm_id            = 700200
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        vlan_id          = 4001
        mac_address      = "00:00:5e:00:53:02"
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        ]
        data_datastore_id = "library-storage"
      }
    }
    ingress = []
  }

  expect_failures = [var.guests]
}

run "reject_duplicate_guest_mac" {
  command = plan

  variables {
    guests = {
      nomad = {
        vm_id            = 700100
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        vlan_id          = 4001
        mac_address      = "00:00:5e:00:53:01"
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        ]
        data_datastore_id = "library-storage"
      }
      forgejo = {
        vm_id            = 700200
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        vlan_id          = 4001
        mac_address      = "00:00:5e:00:53:01"
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
        ]
        data_datastore_id = "library-storage"
      }
    }
  }

  expect_failures = [var.guests]
}

run "reject_ingress_to_unassigned_guest" {
  command = plan

  variables {
    ingress = [{
      name = "foreign", host = "not-owned", hostname = "foreign", group = "biz",
      port = 3000, sso = true, source_cidrs = ["192.0.2.53/32"]
    }]
  }

  expect_failures = [var.ingress]
}

run "reject_missing_parent_node" {
  command = plan

  variables {
    nodes = {}
  }

  expect_failures = [proxmox_virtual_environment_container.guest]
}

run "reject_library_egress_beyond_dns" {
  command = plan

  variables {
    guests = {
      forgejo = {
        vm_id            = 700200
        node_name        = "node-a"
        template_file_id = "templates:vztmpl/debian.tar.zst"
        datastore_id     = "guest-storage"
        bridge           = "vmbr0"
        vlan_id          = 4001
        mac_address      = "00:00:5e:00:53:02"
        egress_rules = [
          { protocol = "udp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "tcp", port = 53, dest_cidr = "192.0.2.53/32" },
          { protocol = "udp", port = 123, dest_cidr = "198.51.100.10/32" },
        ]
        data_datastore_id = "library-storage"
      }
    }
    ingress = []
  }

  expect_failures = [var.guests]
}
