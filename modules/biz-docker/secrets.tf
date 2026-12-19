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
  for_each = local.app_secret_entries

  mount        = each.value.mount
  name         = each.value.path
  disable_read = true
  data_json_wo = jsonencode({
    (each.value.field) = random_password.app[each.key].result
  })
  data_json_wo_version = 1

  lifecycle {
    prevent_destroy = true
  }
}
