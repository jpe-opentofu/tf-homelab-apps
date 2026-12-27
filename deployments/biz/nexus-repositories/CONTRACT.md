# Biz Nexus repositories

This root owns two independent proxy repositories: Ansible Galaxy at
`https://galaxy.ansible.com` and the OpenTofu registry at
`https://registry.opentofu.org`. It manages no hosted or group repositories.

Both repositories use a 60-minute metadata age, unlimited component age, a
five-minute not-found cache, and automatic blocking when an upstream is
unavailable so cached components remain available. No cleanup policy is
configured.

The protected workspace supplies `nexus_server_url`, `nexus_kv_mount`, and
`nexus_secret_path`. The root signs in as Nexus's built-in `admin` user. Its
password is the `admin_password` field of the OpenBao KV v2 record at that
path, which the guest's Ansible role seeds. It is read ephemerally using the
job's OpenBao workload identity.
