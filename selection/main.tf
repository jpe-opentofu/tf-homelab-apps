terraform {
  required_version = ">= 1.11.0, < 2.0.0"
}

variable "selector" {
  description = "Select all enabled apps, an area, or one enabled app."
  type        = string

  validation {
    condition     = can(regex("^(all|area/[a-z_][a-z0-9_]*|app/[a-z_][a-z0-9_]*/[a-z_][a-z0-9_]*)$", var.selector))
    error_message = "Use all, area/<area>, or app/<area>/<app>."
  }
}

variable "apps_catalog" {
  description = "Protected runtime catalog. Never commit production catalog values."
  sensitive   = true
  type = object({
    version = number
    apps = map(object({
      area           = string
      enabled        = bool
      role           = string
      host_group     = string
      infrastructure = set(string)
      dependencies   = set(string)
      hostname_label = optional(string, null)
      auth = optional(object({
        provider     = string
        policy       = string
        bypass_paths = list(string)
      }), null)
      monitoring = optional(object({
        probe = object({
          path          = string
          expect_status = number
        })
      }), null)
    }))
    dependencies = map(object({
      infrastructure = set(string)
      role           = string
      host_group     = string
    }))
    areas = optional(map(object({
      opentofu = object({
        repo = string
        root = string
      })
      ansible = object({
        repo = string
      })
    })), null)
  })

  validation {
    condition     = var.apps_catalog.version == 1
    error_message = "Only catalog version 1 is supported."
  }

  validation {
    condition = alltrue([
      for id, app in var.apps_catalog.apps :
      can(regex("^[a-z_][a-z0-9_]*$", id)) && can(regex("^[a-z_][a-z0-9_]*$", app.area)) &&
      length(setsubtract(app.dependencies, toset(keys(var.apps_catalog.dependencies)))) == 0
    ])
    error_message = "Apps require valid IDs and areas, and known dependencies."
  }
}

variable "deployment_units" {
  description = "Protected mapping of public unit IDs to complete roots and existing workspaces."
  sensitive   = true
  type = map(object({
    root      = string
    workspace = string
    stage     = number
    requires  = optional(set(string), [])
  }))

  validation {
    condition = alltrue([
      for id, unit in var.deployment_units :
      can(regex("^[a-z][a-z0-9_]*$", id)) &&
      can(regex("^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$", unit.root)) &&
      can(regex("^[a-z][a-z0-9-]*$", unit.workspace)) &&
      contains([0, 1], unit.stage) &&
      alltrue([for dependency in unit.requires : try(var.deployment_units[dependency].stage < unit.stage, false)])
    ])
    error_message = "Unit IDs must match ^[a-z][a-z0-9_]*$, workspace names ^[a-z][a-z0-9-]*$, and roots ^[A-Za-z0-9_-]+(/[A-Za-z0-9_-]+)*$. Stages must be 0 or 1 and prerequisites must exist in an earlier stage."
  }
}

locals {
  selected_apps = {
    for id, app in var.apps_catalog.apps : id => app
    if app.enabled && (
      var.selector == "all" ||
      var.selector == "area/${app.area}" ||
      var.selector == "app/${app.area}/${id}"
    )
  }
  dependencies = toset(flatten([for app in local.selected_apps : tolist(app.dependencies)]))
  direct_units = toset(concat(
    flatten([for app in local.selected_apps : tolist(app.infrastructure)]),
    flatten([for id in local.dependencies : try(tolist(var.apps_catalog.dependencies[id].infrastructure), [])]),
  ))
  # Two explicit stages make the dependency graph acyclic. Stage 0 has no prerequisites.
  selected_units = setunion(local.direct_units, toset(flatten([
    for id in local.direct_units : try(tolist(var.deployment_units[id].requires), [])
  ])))
  catalog_units = toset(concat(
    flatten([for app in var.apps_catalog.apps : tolist(app.infrastructure)]),
    flatten([for dependency in var.apps_catalog.dependencies : tolist(dependency.infrastructure)]),
  ))
}

output "launch" {
  description = "Only public deployment unit IDs leave the protected selector job."
  sensitive   = true
  value = {
    stage0 = sort([for id in local.selected_units : id if try(var.deployment_units[id].stage == 0, false)])
    stage1 = sort([for id in local.selected_units : id if try(var.deployment_units[id].stage == 1, false)])
  }

  precondition {
    condition     = nonsensitive(length(local.selected_units) > 0)
    error_message = "The selection must resolve at least one deployment unit."
  }

  precondition {
    condition     = nonsensitive(length(local.selected_apps) > 0)
    error_message = "The selector must match at least one enabled app; unknown or disabled app selections are refused."
  }

  precondition {
    condition     = nonsensitive(length(setsubtract(local.catalog_units, toset(keys(var.deployment_units)))) == 0)
    error_message = "Every catalog infrastructure reference must map to a deployment unit."
  }

  precondition {
    condition = nonsensitive(alltrue(flatten([
      for app in local.selected_apps : [
        for dependency in app.dependencies : [
          for prerequisite in try(var.apps_catalog.dependencies[dependency].infrastructure, []) : [
            for unit in app.infrastructure :
            prerequisite == unit || try(var.deployment_units[prerequisite].stage < var.deployment_units[unit].stage, false)
          ]
        ]
      ]
    ])))
    error_message = "A dependency in a different deployment unit must run in an earlier stage."
  }
}

output "workspace_plan" {
  description = "Private, deduplicated whole workspace names for plan-only dispatch by stage."
  sensitive   = true
  value = {
    for stage in [0, 1] : "stage${stage}" => sort(distinct([
      for id in local.selected_units : var.deployment_units[id].workspace
      if try(var.deployment_units[id].stage == stage, false)
    ]))
  }
}
