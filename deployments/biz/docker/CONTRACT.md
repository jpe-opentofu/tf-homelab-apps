# Apps Docker deployment

This root owns the explicitly assigned apps guests, their root disks, network
interfaces, guest firewall, and one inventory object. The catalog infrastructure
unit is `biz_docker`. The Terrakube workspace is `tf-homelab-apps-biz-docker`.

Supply `TF_CLOUD_HOSTNAME`, `TF_CLOUD_ORGANIZATION`, and `TF_WORKSPACE` through the
private runner. Native Terrakube workspace inputs are the authoritative private
source; the selector must use that same catalog snapshot. Run whole-workspace
plans and approved saved-plan applies through native Terrakube jobs.
Selecting an app chooses this deployment unit; it must never filter the resource
map. Existing guests require a separately reviewed ownership transfer before
import, with their prior state ownership removed. Do not apply two states to the
same guest.

Required private inputs:

| Input | Contract |
| --- | --- |
| `apps_hosts` | Sole assignment of owned guests, keyed by app name. Identity, placement, sizing, optional persistent data mounts, and optional non-proxy rules follow `variables.tf`. Memory defaults to 2048 MiB and swap to one quarter of memory (at least 256 MiB). |
| `nodes`, `domain` | Existing parent-node roles and DHCP DNS suffix for the established `pct` transport. |
| `apps_catalog` | Version 1 shared catalog, including app selection, dependencies, and `database_consumers` as a list of `{name, cluster, source_area, password_secret, extensions?, connection_limit?}` objects. Consumers carry an OpenBao password path reference but no secret value. |
| `app_secret_paths` | Private OpenBao KV v2 path references for generated app and admin secrets. Each app name must match its database consumer's `name`; the database `password_secret` descriptor comes from that record. A mount/path pair can be owned by only one generated secret. |
| `proxmox_endpoint` | HTTPS API endpoint without credentials. |
| `inventory_endpoint`, `inventory_region`, `inventory_bucket`, `inventory_key` | Existing S3-compatible service; key must be `apps/biz/docker/<name>.json`. |
| `ingress` | Optional routes with guest keys and explicit source CIDRs; each port drives guest TCP rules and published route metadata. |

Guest identity is generated once as `<app-key>-<guest-id>` and reused for the
hypervisor hostname, inventory key, DNS target, and ingress backend. Placement is
the supplied existing `node_name`; `biz` identifies the area/network, not a
hardcoded parent node. Nothing discovers or imports guests from another state.
`apps_hosts = {}` is an explicit decommission request: review its native plan
before approval. No protection or second assignment allowlist blocks a rebuild.

The deployment uses the native `bpg/proxmox`, `hashicorp/aws`, `hashicorp/random`, and `hashicorp/vault` providers.
Terrakube's workload identity integration supplies short-lived credentials using
the providers' environment variables. No provider credential is a Terraform
variable, resource value, output, or catalog field. Deployment metadata and
inventory are private and persist in the restricted workspace state.

`apps_hosts[*].data_mounts` is a per-app map of persistent ZFS datasets. Each
entry declares the host dataset and its mount point, snapshot policy, replication
membership, and one or more guest mount points. The Proxmox mount uses a host
directory and intentionally omits `size`. `storage_datasets` in the private
inventory publishes the dataset declaration for the generic node-storage
consumer; that consumer creates the dataset and includes replicated entries in
the existing ZFS snapshot/replication set. Twenty can keep its local uploads,
Valkey AOF, and Compose files in subdirectories of one per-app dataset.

For every `app_secret_paths` descriptor, this root creates a stable
`random_password` resource and writes the value to its declared OpenBao KV v2
field. `prevent_destroy` blocks accidental rotation or deletion. Inventory
contains only the KV mount/path/field references needed by the configuration
consumer; generated values are never outputs.

The platform must already provide the node, rootfs datastore, template, network
bridge, VLAN, DHCP/DNS service, enabled cluster firewall, S3 bucket, and scoped
write identity. This root manages none of those shared resources. The generic
node-storage consumer provisions declared data datasets. Guests receive DHCP
addresses, use unprivileged Docker nesting, allow DHCP through their firewall,
and default to dropping inbound traffic. Ingress routes generate TCP allows
from declared source CIDRs. Optional non-proxy ingress rules allow TCP/UDP
ports from their declared sources; outbound traffic is accepted. The existing `pct`
transport reaches guests through the parent node and needs no guest SSH password.

The inventory publishes `containers`, `storage_datasets`, scoped `nodes`,
`domain`, `apps_catalog`, and `ingress`. Container `ip` and `fqdn` are DNS names;
`vmid`, `proxmox_vmid`, and
`ansible_pct_vmid` agree. Tags provide catalog group membership. Every enabled
app and dependency assigned to `biz_docker` must have a matching guest tag.
Publishing route metadata does not configure Traefik or DNS. An upstream
consumer must explicitly ingest this dedicated inventory object before routes
are live; this root does not claim or implement that shared integration.

Credential-free checks from this directory:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

The native tests mock providers, exercise the published catalog/transport and
DHCP/firewall contract in a mocked apply, then plan the unchanged named guest.
They also cover explicit decommission and reject missing parent metadata, a
shared inventory key, foreign ingress backends, source-free exposure, missing
groups, unknown dependencies, and API paths embedded in provider addresses.
They do not prove a live deployment or runtime connectivity.
