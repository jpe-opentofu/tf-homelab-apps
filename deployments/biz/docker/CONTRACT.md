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

Workspace inputs locate the private desired-state object, source platform inventory, and published inventory:

| Input | Contract |
| --- | --- |
| `deployment_bucket`, `deployment_key` | S3 object holding the desired state. |
| `deployment_section`, `network_key` | This deployment's section and the isolated network its guests join. |
| `inventory_bucket`, `inventory_key` | Existing bucket for the published inventory; key must be `apps/biz/docker/<name>.json`. |
| `platform_inventory_key` | Object key of the platform inventory in `inventory_bucket`, which supplies syslog frontend ports and apt cache URLs. |
| `proxmox_kv_mount`, `proxmox_secret_path` | OpenBao KV v2 mount and path of the Proxmox API record below. |
| `object_storage_kv_mount`, `object_storage_secret_path` | OpenBao KV v2 mount and path of the object-storage record below. |

Provider credentials and endpoints come from OpenBao, read as ephemeral values with the
job's workload-identity token: the Proxmox API record (`PROXMOX_VE_ENDPOINT`,
`PROXMOX_VE_API_TOKEN`, optional `PROXMOX_VE_INSECURE`) and the object-storage record
(`S3_ENDPOINT`, `S3_REGION`, `S3_ACCESS_KEY_ID`, `S3_SECRET_ACCESS_KEY`). Both endpoints must
be HTTPS base addresses; the plan fails otherwise. Every input is required and has no default.

The desired-state object supplies every environment value:

| Field | Contract |
| --- | --- |
| `<deployment_section>.hosts` | Assigned guests keyed by app name, in the `apps_hosts` shape of `modules/biz-docker`. |
| `<deployment_section>.secret_paths` | Per-app OpenBao KV v2 mount/path/field references for the app's generated passwords. |
| `<deployment_section>.ingress` | Optional routes with guest keys and explicit source CIDRs; each port drives guest TCP rules and published route metadata. |
| `nodes`, `domain` | Existing parent-node roles and DHCP DNS suffix for the established `pct` transport. |
| `isolated_networks.<network_key>.vlan` | VLAN tag of the guests' isolated network. |
| `apps_catalog` | Version 1 shared catalog with app selection, dependencies, area metadata, and database consumers. |

Each `apps_catalog.database_consumers` entry is an object with `name`, `cluster`,
`source_area`, and `password_secret` (`service`, `instance`, `access`, `kind`). It may
include `extensions` and `connection_limit`. The secret identity tuple contains no
resolved path or secret value. An app may declare any secret names under
`app_secret_paths`. An app that is a consumer must declare `database_password`, which
supplies the private KV v2 mount, path, and field used for the generated database
password; other apps must not use that name.
Each generated secret owns a whole KV v2 record, so its mount/path pair must be
unique across all app, admin, and database secrets.

An app whose image is built from source may name a `build_host`: the `address`, `user`,
and public `ssh_host_key` of the guest that builds it, and optional build `args`.

Guest memory defaults to 2048 MiB; swap defaults to 512 MiB and must be at least
one quarter of memory or 256 MiB, whichever is greater.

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
entry declares the host dataset, snapshot policy, replication membership, and
one or more guest mount points. A mount's `backup` defaults to `false`.
`storage_datasets` and each container's `storage_mounts` in private inventory
publish these declarations for the node-side consumer, which creates the datasets
and applies the mounts after container creation. Replicated datasets join the
existing ZFS snapshot/replication set. Twenty can keep its local uploads, Valkey
AOF, and Compose files in subdirectories of one per-app dataset.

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
ports from their declared sources. Each guest's optional `egress_rules` generate
TCP or UDP allows to declared destination CIDRs, and `https_egress` allows HTTPS
to any public address for a guest whose web domains the network gateway limits. Other
outbound traffic is accepted. The existing `pct` transport reaches guests through the parent node and needs no guest SSH password.

The inventory publishes `containers`, `storage_datasets`, scoped `nodes`,
`domain`, `apps_catalog`, `constants`, and `ingress`. Container `ip` and `fqdn` are DNS names;
`vmid`, `proxmox_vmid`, and
`ansible_pct_vmid` agree. Tags provide catalog group membership. Every enabled
app and dependency assigned to `biz_docker` must have a matching guest tag.
Publishing route metadata does not configure Traefik or DNS. An upstream
consumer must explicitly ingest this dedicated inventory object before routes
are live; this root does not claim or implement that shared integration.

The inventory also publishes these platform constants:

| Field | Contract |
| --- | --- |
| `constants.syslog_port_map` | Standard syslog frontend ports by family, including `linux`; high ports are omitted. |
| `cache_proxy_urls.apt_cache` | Platform apt cache URLs in probe order; guests install packages only through them. |
| `cache_proxy_urls.registry` | Platform container registry cache URLs, one per platform guest tagged `registry`; empty when there is none. |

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
