# Resources moved into modules/biz-docker keep their state.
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

moved {
  from = vault_kv_secret_v2.app
  to   = module.biz_docker.vault_kv_secret_v2.app
}
