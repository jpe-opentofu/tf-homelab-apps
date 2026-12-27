# Biz Library deployment

This root owns the explicitly assigned `nomad` and `forgejo` guests, their root
disks, DHCP network interfaces, guest firewalls, one persistent data-disk
declaration per guest, and one private inventory object. The catalog unit is
`biz_library`; its Terrakube workspace is `tf-homelab-apps-biz-library`.

Supply `TF_CLOUD_HOSTNAME`, `TF_CLOUD_ORGANIZATION`, and `TF_WORKSPACE` through
the private runner. Native Terrakube workspace inputs are the authoritative
private source. Credentialed plans and approved saved-plan applies run through
native Terrakube jobs.

The desired-state object supplies every environment value:

| Field | Contract |
| --- | --- |
| `<deployment_section>.hosts` | Exactly two guests keyed by `nomad` and `forgejo`, using the private `hosts` shape below. |
| `nodes` | Existing parent-node metadata; each guest's `node_name` must be present. |
| `domain` | DHCP DNS suffix used with the generated guest names. |
| `isolated_networks.<network_key>.vlan` | VLAN tag of the guest networks. |

Each private host record supplies the guest ID, parent node, template,
root and data-store datastores, bridge, MAC, and DNS resolver egress rules. The
section also supplies the `ingress` records for the guests; their `source_cidrs`
lists contain the reverse proxy's addresses, the only sources allowed to reach
each declared port. The module exports matching ingress metadata for the
shared reverse-proxy inventory. DNS resolver rules allow TCP and UDP port 53
only to declared destinations. Guest names and DNS identities are generated as
`nomad-<guest-id>`, `nomad-<guest-id>.<domain>`, `forgejo-<guest-id>`, and
`forgejo-<guest-id>.<domain>`. Both guests are unprivileged LXCs with Docker
nesting, DHCP, and no rebuild protection: `nomad` carries 4 vCPU, 8192 MiB
memory, and a 32 GiB root disk; `forgejo` carries 2 vCPU, 4096 MiB memory, and
a 16 GiB root disk.

Each LXC resource allocates and attaches one mount on its configured
data-store datastore — 1024 GiB at `/var/nomad/library` for `nomad`, 300 GiB at
`/var/lib/forgejo` for `forgejo` — with backup and replication disabled.
Snapshot policy for these datasets is decided on the Proxmox host, outside this
repository. Outbound HTTPS is allowed to public addresses through the existing
network gateway policy.

Proxmox and object-storage credentials are read as ephemeral OpenBao values
with the job's workload-identity token. The inventory object contains guest
identity, parent-node metadata, and ingress metadata. The
downstream inventory publisher must include this object before the Ansible
inventory loader can see the guests.

The existing `tf-terrakube` deployment-unit input must add `biz_library` with
root `deployments/biz/library`, workspace `tf-homelab-apps-biz-library`, and
stage `0` before this root can receive a remote workspace. That repository is
outside this change.

Credential-free checks from this directory:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

These checks use synthetic inputs and mocked providers. They do not prove a live deployment, private input completeness, or inventory publication.
