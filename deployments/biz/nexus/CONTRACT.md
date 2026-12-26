# Biz Nexus deployment

This root owns the explicitly assigned Nexus guest, its root disk, DHCP network
interface, guest firewall, persistent blob-store dataset declaration, and one
private inventory object. The catalog unit is `biz_nexus`; its Terrakube
workspace is `tf-homelab-apps-biz-nexus`.

Supply `TF_CLOUD_HOSTNAME`, `TF_CLOUD_ORGANIZATION`, and `TF_WORKSPACE` through
the private runner. Native Terrakube workspace inputs are the authoritative
private source. Credentialed plans and approved saved-plan applies run through
native Terrakube jobs.

The desired-state object supplies every environment value:

| Field | Contract |
| --- | --- |
| `<deployment_section>.hosts` | Exactly one guest keyed by `nexus`, using the private `hosts` shape below. |
| `nodes` | Existing parent-node metadata; the guest's `node_name` must be present. |
| `domain` | DHCP DNS suffix used with the generated guest name. |
| `isolated_networks.<network_key>.vlan` | VLAN tag of the guest network. |

The private `nexus` host record supplies the guest ID, parent node, template,
root datastore, bridge, MAC, ingress client CIDRs, DNS resolver egress rules,
and blob-store pool, dataset, and host mountpoint. DNS resolver rules allow TCP
and UDP port 53 only to declared destinations. The guest name and DNS identity
are generated as `nexus-<guest-id>` and `nexus-<guest-id>.<domain>`. The guest
is an unprivileged LXC with 4 vCPU, 8192 MiB memory, a 16 GiB root disk, DHCP,
and no rebuild protection.

The module publishes one 100 GiB persistent dataset declaration and one mount at
`/var/nexus/blobs`, with backup disabled. The node-side storage consumer creates
the dataset and applies the mount after container creation. The role stores the
default Nexus blob store beneath this mount. Inbound traffic is limited to
declared TCP/8081 client CIDRs. Outbound HTTPS is allowed to public addresses
through the existing network gateway policy.

Proxmox and object-storage credentials are read as ephemeral OpenBao values
with the job's workload-identity token. The inventory object contains only
guest identity, parent-node metadata, and the storage declaration. The
downstream inventory publisher must include this object before the Ansible
inventory loader can see the Nexus guest.

The existing `tf-terrakube` deployment-unit input must add `biz_nexus` with
root `deployments/biz/nexus`, workspace `tf-homelab-apps-biz-nexus`, and stage
`0` before this root can receive a remote workspace. That repository is outside
this change.

Credential-free checks from this directory:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

These checks use synthetic inputs and mocked providers. They do not prove a live deployment, private input completeness, or inventory publication.
