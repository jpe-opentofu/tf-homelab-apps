# Biz Nexus deployment

This root owns the explicitly assigned Nexus guest, its root disk, DHCP network
interface, guest firewall, persistent blob-store dataset declaration, and one
private inventory object. The catalog unit is `biz_nexus`; its Terrakube
workspace is `tf-homelab-apps-biz-nexus`.

The desired-state object supplies every environment value:

| Field | Contract |
| --- | --- |
| `<deployment_section>.hosts` | Exactly one guest keyed by `nexus`, using the private `hosts` shape below. |
| `nodes` | Existing parent-node metadata; the guest's `node_name` must be present. |
| `domain` | DHCP DNS suffix used with the generated guest name. |
| `isolated_networks.<network_key>.vlan` | VLAN tag of the guest network. |

The private `nexus` host record supplies the guest ID, parent node, template,
root and blob-store datastores, bridge, MAC, and declared egress rules. The
section also supplies exactly one `nexus-package-cache` ingress record. Its `source_cidrs` list contains the
reverse proxy's addresses; those are the only sources allowed to reach
TCP/8081. The module exports matching ingress metadata for the
shared reverse-proxy inventory. Egress rules must include TCP and UDP port 53
and may add other TCP or UDP ports except 443, each to an explicit destination.
Optional `ingress_rules` admit other TCP or UDP ports except 8081, each from an
explicit source.
The guest name and DNS identity are generated as
`nexus-<guest-id>` and `nexus-<guest-id>.<domain>`. The guest is an
unprivileged LXC with 4 vCPU, 8192 MiB memory, a 16 GiB root disk, DHCP, and no
rebuild protection.

The LXC resource allocates and attaches a 100 GiB mount on the configured
blob-store datastore at `/var/nexus/blobs`, with backup and replication disabled.
The Ansible service unit checks that the path is a mountpoint before starting.
The role stores the default Nexus blob store beneath this path. Outbound HTTPS
is allowed to public addresses through the existing network gateway policy.

The [README](../../../README.md) describes the inputs, the credentials and the checks.
The inventory object contains guest
identity, parent-node metadata, and ingress metadata. Its key is under
`ansible_inventory/`, the prefix from which the shared Ansible inventory loader
adds guests.
