mock_provider "sonatyperepo" {}
mock_provider "vault" {
  mock_data "vault_kv_secret_v2" {
    defaults = {
      data = {
        NXRM_SERVER_URL      = "https://nexus.invalid"
        NXRM_SERVER_USERNAME = ""
        NXRM_SERVER_PASSWORD = ""
      }
    }
  }
}

variables {
  nexus_kv_mount    = "example-kv"
  nexus_secret_path = "example/nexus"
}

run "repositories_use_the_required_proxy_cache_rules" {
  command = plan

  assert {
    condition = (
      alltrue([
        for repository in [
          sonatyperepo_repository_ansiblegalaxy_proxy.ansible_galaxy,
          sonatyperepo_repository_terraform_proxy.opentofu_registry,
        ] : repository.proxy.content_max_age == -1 &&
        repository.proxy.metadata_max_age >= 0 && repository.proxy.metadata_max_age <= 60 &&
        repository.negative_cache.enabled &&
        repository.negative_cache.time_to_live > 0 && repository.negative_cache.time_to_live <= 60 &&
        !repository.http_client.blocked && repository.http_client.auto_block &&
        repository.cleanup == null
      ]) &&
      sonatyperepo_repository_ansiblegalaxy_proxy.ansible_galaxy.proxy.remote_url == "https://galaxy.ansible.com" &&
      sonatyperepo_repository_terraform_proxy.opentofu_registry.proxy.remote_url == "https://registry.opentofu.org"
    )
    error_message = "Both proxy repositories must use the requested upstreams and resilient cache policy without cleanup policies."
  }
}
