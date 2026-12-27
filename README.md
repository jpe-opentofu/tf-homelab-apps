# Application deployment units

This repository defines complete OpenTofu deployment roots and a reusable native
HCL selector. Infrastructure plans and applies run through existing Terrakube
workspaces from an authorized local client or the workspace UI. GitHub Actions runs
formatting, validation, and synthetic tests only.

## Select a scope

The provider-free `selection/` module accepts these explicit scope forms:

| Selector | Result |
| --- | --- |
| `all` | Units for every enabled app and its dependencies |
| `area/biz` | Units for enabled apps in `biz` and their dependencies |
| `app/biz/twenty` | Units for enabled app `twenty` in `biz` and its dependencies |

Selection resolves catalog dependencies and deployment-unit prerequisites, then
deduplicates the result into `stage0` and `stage1`. Unknown selectors, explicitly
selected disabled apps, unknown references, and invalid ordering fail. There is no
implicit `all` selection.

Load `apps_catalog` (kept in the private desired-state object) and `deployment_units` from their protected runtime source.
Use the same catalog revision as the deployment workspaces. The selector does not
replace workspace inputs. With those inputs available through native OpenTofu
variable configuration, evaluate one scope locally:

```console
tofu -chdir=selection init -backend=false -input=false
tofu -chdir=selection plan -input=false -var=selector=all -out=selection.tfplan
tofu -chdir=selection show -json selection.tfplan | jq '.planned_values.outputs.launch.value'
```

Use `-var=selector=area/biz` or `-var=selector=app/biz/twenty` for the other scopes.
The selector contains no resources or providers; its local plan evaluates selection
and validation only. The `launch` output contains ordered unit IDs, not submitted
jobs. The saved selector plan contains input variables and must remain private.
Do not publish it, the catalog, infrastructure plans, or state.

`selection/` is also a reusable OpenTofu module with the same three inputs. Its
`launch` output remains unit IDs only. The separate sensitive `workspace_plan`
output maps each stage to deduplicated, validated whole workspace names. Existing
HCL consumers can reference the module directly rather than reproduce its rules.

## Execute the selected workspaces

Resolve each selected unit's root and existing workspace from `deployment_units`.
Every workspace receives its complete configuration and full catalog. An app
selection can therefore plan other apps sharing that workspace. Do not remove
unselected resources from the graph or use resource targeting to narrow a run.

1. Use a clean checkout of the approved source revision and the correct workspace
   environment. Confirm the root, workspace, and source configuration.
2. Submit the workspace's native plan-only run, or use `tofu plan` from its configured
   root through the cloud backend. Review the complete remote plan.
3. For apply, use the existing approval-gated plan/apply job. Review that job's own
   plan and approve that job. A separate earlier plan is reference evidence, not
   approval of another job's plan.
4. Verify completion and outputs. Finish required `stage0` workspaces before
   planning or applying `stage1`. Stop dependent work on failure or rejection.

CLI-driven workspaces may hold an older uploaded configuration. A plan-only upload
does not establish that a later UI/API job uses that exact checkout. Check the job's
configuration and plan. When the workspace needs the current configuration uploaded,
use the platform-approved native CLI apply flow from the clean approved checkout,
review its newly created remote plan, and approve its own run. Do not auto-approve,
reuse an unrelated plan ID, or start a duplicate run while a workspace is active.

The [official Terrakube CLI](https://github.com/terrakube-io/terrakube-cli#7-run-a-plan-or-apply-and-wait-for-it)
supports a plan-only command for one existing workspace, using the organization and
workspace selected from protected runtime configuration:

```console
terrakube run plan -o "$TERRAKUBE_ORGANIZATION" -w "$TERRAKUBE_WORKSPACE" -t Plan --wait --timeout 30m
```

The named template must be the approved plan-only template. Approval is a separate
UI or `job approve` operation for the reviewed job; `run apply` starts a job rather
than resuming an arbitrary earlier plan. The CLI 1.0.x reference requires Terrakube
2.34 or later. Installation, deployed compatibility, and live execution have not
been verified by this repository's static tests.

### Plan one selected stage

Use GNU Parallel, not the similarly named moreutils command. It is available through
`nix shell nixpkgs#parallel`. Enable pipeline failure propagation in the local shell,
then submit stage 0 from the successful selector plan:

```console
set -o pipefail
tofu -chdir=selection show -json selection.tfplan |
  jq -r '.planned_values.outputs.workspace_plan.value.stage0[]' |
  nix shell nixpkgs#parallel -c parallel \
    --jobs 1 --halt soon,fail=1 --no-run-if-empty \
    terrakube run plan -o "$TERRAKUBE_ORGANIZATION" \
      -w {} -t Plan --wait --timeout 30m
```

The pipeline starts one whole-workspace plan at a time, stops before another
submission after the first nonzero result, and submits nothing for an empty stage.
After stage 0 succeeds and its dependencies are ready, run the same pipeline with
`stage1[]`. A successful plan does not apply a new dependency; finish any required
approved dependency applies before planning stage 1. Keep workspace names, command
logs, and selector plans in the private execution context.

Use the same pipeline after evaluating `all`, an area, or one app. Local tests prove
GNU Parallel's fail-fast and empty-input behavior using test literals. The official
Terrakube CLI installation, live server compatibility, and remote runs remain
unverified. Applies and approvals remain individual reviewed workspace operations;
there is no apply or approval batch.

Terrakube's [native run triggers](https://terrakube.io/) support fixed workspace
dependencies. They are persistent relationships, not a per-request catalog selector,
and can launch downstream work outside a requested scope. They are not configured
here. Access, workspace onboarding, and approval policy remain platform configuration.

## Runtime contracts

`apps_catalog` has version `1`, an `apps` map, and a `dependencies` map. Each app
contains `area`, `enabled`, `role`, `host_group`, `infrastructure`, and `dependencies`.
Each dependency contains `infrastructure`, `role`, and `host_group`. App and area IDs
start with a lowercase letter or underscore and contain lowercase letters, digits,
or underscores. `all` and area selections exclude disabled apps; a selection must
resolve at least one deployment unit.

`deployment_units` maps unit IDs to `root`, `workspace`, numeric `stage` (`0` or `1`),
and optional `requires` unit IDs. The initial deployment root is
`deployments/biz/docker`, selected by `biz_docker`; its workspace name is runtime
configuration. Prerequisites must exist in an earlier stage. Catalog dependencies
in a different unit must also use an earlier stage; dependencies sharing the same
unit are permitted.

Coordinates match the Terrakube workspace module: unit IDs must match
`^[a-z][a-z0-9_]*$`, workspace names `^[a-z][a-z0-9-]*$`, and roots
`^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$`. Unit IDs are deliberately stricter than the
shared catalog's general infrastructure-reference format. Every catalog reference
must map to a valid unit. Roots need not start with `deployments/`, but must exist in
the approved checkout.

### Desired state for `deployments/biz/docker`

The root reads a private JSON desired-state object from an S3-compatible bucket.
The workspace injects `deployment_bucket`, `deployment_key`, `deployment_section`,
and `network_key`; none has a default. The root takes `domain`, `nodes`, and
`isolated_networks.<network_key>.vlan` from the object's top level and this deployment's guests from
`<deployment_section>`:

| Key under `<deployment_section>` | Contents |
| --- | --- |
| `hosts` | Guests keyed by app name, in the `apps_hosts` shape of `modules/biz-docker` |
| `secret_paths` | Optional OpenBao KV v2 path references, in the `app_secret_paths` shape; secrets sharing a mount and path are written as one record |
| `ingress` | Optional ingress declarations, in the `ingress` shape |

Every guest joins the VLAN of the isolated network named by `network_key`; isolated networks stay
out of the shared CIDR map that other roots trust. The plan fails when the object lacks
`<deployment_section>.hosts`, `isolated_networks.<network_key>.vlan`, `domain`, `nodes`, or
`apps_catalog`; an explicit empty `hosts` map is the reviewed way to decommission every guest.
Workspace variables carry only object coordinates and the inventory key; provider
credentials and endpoints come from OpenBao. `modules/biz-docker` holds the resources
and enforces every type and rule.

## Validation

Run the selector's native tests with OpenTofu 1.11 or later:

```console
tofu -chdir=selection init -backend=false -input=false
tofu -chdir=selection fmt -check -recursive
tofu -chdir=selection validate
tofu -chdir=selection test
```

The suite includes 100 enabled business apps, another area, all three scope forms,
disabled and unknown selections, dependency closure, ordering, and coordinate
validation. Shared contract scenarios use the schema-valid synthetic catalog in
`selection/tests/fixtures/apps_catalog.json`, also used by the Ansible consumer tests.

Public CI checks `selection`, `modules/biz-docker`, `deployments/biz/docker`, `modules/biz-library`,
and `deployments/biz/library`. It initializes without
a backend and runs native synthetic tests; deployment tests mock both providers.
There are no CI credentials, infrastructure plan/apply jobs, or deployment dispatches.

Commit provider lock files. `.gitignore` excludes provider installations, state,
saved plans, runtime variable files, environment files, and local overrides.
