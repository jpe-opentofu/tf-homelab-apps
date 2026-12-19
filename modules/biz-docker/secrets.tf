resource "random_password" "app" {
  for_each = local.app_secret_entries

  length      = each.value.length
  special     = false
  upper       = true
  lower       = true
  numeric     = true
  min_upper   = 1
  min_lower   = 1
  min_numeric = 1

  lifecycle {
    prevent_destroy = true
  }
}

resource "vault_kv_secret_v2" "app" {
  for_each = local.app_secret_records

  mount        = each.value[0].mount
  name         = each.value[0].path
  disable_read = true
  data_json_wo = jsonencode({
    for secret in each.value : secret.field => random_password.app[secret.key].result
  })
  data_json_wo_version = 1

  lifecycle {
    prevent_destroy = true
  }
}
