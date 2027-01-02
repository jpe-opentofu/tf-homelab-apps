moved {
  from = proxmox_virtual_environment_container.nexus
  to   = proxmox_virtual_environment_container.guest
}

moved {
  from = proxmox_virtual_environment_firewall_options.nexus
  to   = proxmox_virtual_environment_firewall_options.guest
}

moved {
  from = proxmox_virtual_environment_firewall_rules.nexus
  to   = proxmox_virtual_environment_firewall_rules.guest
}
