# Application deployment units

Complete OpenTofu roots for application guests. Each root has its own workspace and state in Terrakube and owns only its
private assignment.

| Root | Manages |
| --- | --- |
| [`deployments/biz/docker`](deployments/biz/docker/CONTRACT.md) | the guests that run Docker Compose applications |
| [`deployments/biz/library`](deployments/biz/library/CONTRACT.md) | the Nomad and Forgejo guests |
| [`deployments/biz/nexus`](deployments/biz/nexus/CONTRACT.md) | the package cache guest |
| [`deployments/biz/nexus-repositories`](deployments/biz/nexus-repositories/CONTRACT.md) | the proxy repositories in Nexus |

## Installation

OpenTofu in the version of `.opentofu-version`. In a root or module folder:

```sh
tofu init -backend=false
```

## Usage

These checks need no credentials; the tests mock every provider:

```sh
tofu fmt -check -recursive
tofu validate
tofu test
```

Plans and applies run in Terrakube with the complete configuration of a workspace, never for a part of it. Review the
plan of the job that you approve. `TF_CLOUD_HOSTNAME`, `TF_CLOUD_ORGANIZATION` and `TF_WORKSPACE` select the workspace.

## Inputs of the guest roots

`docker`, `library` and `nexus` read their guests from a private JSON object, the desired state. Workspace inputs say where
it is. Every input is required and has no default.

| Input | Meaning |
| --- | --- |
| `deployment_bucket`, `deployment_key` | the S3 object with the desired state |
| `deployment_section`, `network_key` | the section of this deployment, and the isolated network that its guests join |
| `inventory_bucket`, `inventory_key` | where the root publishes its inventory |
| `proxmox_kv_mount`, `proxmox_secret_path` | KV v2 record with `PROXMOX_VE_ENDPOINT`, `PROXMOX_VE_API_TOKEN` and optional `PROXMOX_VE_INSECURE` |
| `object_storage_kv_mount`, `object_storage_secret_path` | KV v2 record with `S3_ENDPOINT`, `S3_REGION`, `S3_ACCESS_KEY_ID` and `S3_SECRET_ACCESS_KEY` |

The roots read both records from OpenBao as ephemeral values with the workload identity of the job, so no credential is in a variable,
the state or an output. Both endpoints must be HTTPS base addresses. The `CONTRACT.md` of a root describes its section of
the desired state and its inventory.
