# Resources moved into modules/biz-docker keep their state. The OpenBao records
# are now keyed by mount and path, one per record, so they have no earlier
# instance to move.
moved {
  from = proxmox_virtual_environment_container.apps
  to   = module.biz_docker.proxmox_virtual_environment_container.apps
}

moved {
  from = proxmox_virtual_environment_firewall_options.apps
  to   = module.biz_docker.proxmox_virtual_environment_firewall_options.apps
}

moved {
  from = proxmox_virtual_environment_firewall_rules.apps
  to   = module.biz_docker.proxmox_virtual_environment_firewall_rules.apps
}

moved {
  from = aws_s3_object.inventory
  to   = module.biz_docker.aws_s3_object.inventory
}

moved {
  from = random_password.app
  to   = module.biz_docker.random_password.app
}
