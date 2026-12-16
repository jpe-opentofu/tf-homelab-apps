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
| `apps_hosts` | Sole explicit assignment of guests exclusively owned by this workspace, keyed by app name. Includes ID, existing parent node, Debian template, datastore, bridge, VLAN, MAC, tags, sizing, and optional non-proxy ingress rules. See `variables.tf`. |
| `nodes`, `domain` | Existing parent-node roles and DHCP DNS suffix for the established `pct` transport. |
| `apps_catalog` | Version 1 shared catalog, including app selection fields and declared dependencies; no runtime application settings. |
| `proxmox_endpoint` | HTTPS API endpoint without credentials. |
| `inventory_endpoint`, `inventory_region`, `inventory_bucket`, `inventory_key` | Existing S3-compatible service; key must be `apps/biz/docker/<name>.json`. |
| `ingress` | Optional route table entries referencing this root's guest keys, each with explicit source CIDRs. One port declaration drives both guest TCP rules and published route metadata. |

Guest identity is generated once as `<app-key>-<guest-id>` and reused for the
hypervisor hostname, inventory key, DNS target, and ingress backend. Placement is
the supplied existing `node_name`; `biz` identifies the area/network, not a
hardcoded parent node. Nothing discovers or imports guests from another state.
`apps_hosts = {}` is an explicit decommission request: review its native plan
before approval. No protection or second assignment allowlist blocks a rebuild.

The deployment uses the native `bpg/proxmox` and `hashicorp/aws` providers.
Terrakube's workload identity integration supplies short-lived credentials using
the providers' environment variables. No credential is a Terraform variable,
resource value, output, or catalog field. Deployment metadata and inventory are
private and persist in the restricted workspace state. Application credentials
belong to the runtime secret mechanism and must never enter this root.

The platform must already provide the node, datastore, template, network bridge,
VLAN, DHCP/DNS service, enabled cluster firewall, S3 bucket, and scoped write
identity. This root manages none of those shared resources. Guests receive DHCP
addresses, use unprivileged Docker nesting, allow DHCP through their firewall,
and default to dropping inbound traffic. Ingress routes generate TCP allows
from declared source CIDRs. Optional non-proxy ingress rules allow TCP/UDP
ports from their declared sources; outbound traffic is accepted. The existing `pct`
transport reaches guests through the parent node and needs no guest SSH password.

The inventory publishes `containers`, scoped `nodes`, `domain`, `apps_catalog`,
and `ingress`. Container `ip` and `fqdn` are DNS names; `vmid`, `proxmox_vmid`, and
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
