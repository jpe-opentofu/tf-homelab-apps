# Application infrastructure

Applications use vendor container images in a shared, unprivileged Docker LXC.
This form reuses their packaged runtime; Ansible owns application configuration.
OpenTofu owns the explicitly assigned guest shell and its inventory contract.

## Scope

- Keep each deployment root independent. Manage only its private assignment;
  never discover, import, or duplicate resources owned by another workspace.
- Read the deployment's `CONTRACT.md` before changing its input or output shape.
  Keep inventory producers and consumers compatible.
- Generate guest names from the app key and guest ID. Use DHCP and DNS targets.
  Keep guests rebuildable without destroy protection.
- Keep topology, credentials, and runtime application settings out of this
  public repository. Use private workspace inputs and ephemeral provider access.
- Credentialed plans, imports, and applies run through native Terrakube jobs.
  App selection chooses complete deployment units, never a filtered resource map.

## Validation

Run checks from each changed OpenTofu root, including `selection` when applicable:

```sh
tofu init -backend=false
tofu fmt -check -recursive
tofu validate
tofu test
```

Deployment tests use native provider mocks and synthetic inputs. Distinguish
source validation from live deployment and consumer integration evidence.

## Releases

Use conventional commits. The shared release workflow owns release pull requests
and tags through the root release-please configuration. Do not manually advance
the manifest or claim a release from a local validation result.
