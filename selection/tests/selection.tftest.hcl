variables {
  selector = "all"
  apps_catalog = {
    version = 1
    apps = merge(
      { for index in range(99) : format("synthetic_%03d", index) => {
        area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
        infrastructure = ["biz_docker"], dependencies = ["shared"]
      } },
      {
        twenty = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = ["biz_docker"], dependencies = ["shared"]
        }
        other = {
          area           = "other", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = ["other_docker"], dependencies = ["shared"]
        }
        disabled = {
          area           = "biz", enabled = false, role = "synthetic", host_group = "synthetic"
          infrastructure = ["disabled_docker"], dependencies = []
        }
      }
    )
    dependencies = {
      shared = { infrastructure = ["base"], role = "synthetic", host_group = "synthetic" }
    }
  }
  deployment_units = {
    base            = { root = "deployments/common/base", workspace = "synthetic-base", stage = 0 }
    biz_docker      = { root = "deployments/biz/docker", workspace = "synthetic-biz", stage = 1, requires = ["base"] }
    other_docker    = { root = "deployments/other/docker", workspace = "synthetic-other", stage = 1, requires = ["base"] }
    disabled_docker = { root = "deployments/biz/disabled", workspace = "synthetic-disabled", stage = 1 }
  }
}

run "all_100_business_apps_and_other_area" {
  command = plan
  assert {
    condition     = length([for app in var.apps_catalog.apps : app if app.enabled && app.area == "biz"]) == 100
    error_message = "The scale fixture must exercise 100 enabled business apps."
  }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && output.launch.stage1 == tolist(["biz_docker", "other_docker"])
    error_message = "All must deduplicate dependencies and exclude disabled units."
  }
}

run "business_area" {
  command = plan
  variables { selector = "area/biz" }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && output.launch.stage1 == tolist(["biz_docker"])
    error_message = "Business selection must exclude the other area and deduplicate dependencies."
  }
}

run "one_app" {
  command = plan
  variables { selector = "app/biz/twenty" }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && output.launch.stage1 == tolist(["biz_docker"])
    error_message = "One app must select its complete workspace and dependencies."
  }
}

run "unit_prerequisite_closure" {
  command = plan
  variables {
    selector = "app/biz/twenty"
    apps_catalog = {
      version = 1
      apps = {
        twenty = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = ["biz_docker"], dependencies = []
        }
      }
      dependencies = {}
    }
  }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && output.launch.stage1 == tolist(["biz_docker"])
    error_message = "Unit prerequisites must be included even without catalog dependencies."
  }
}

run "unknown_app" {
  command = plan
  variables { selector = "app/biz/missing" }
  expect_failures = [output.launch]
}

run "disabled_app" {
  command = plan
  variables { selector = "app/biz/disabled" }
  expect_failures = [output.launch]
}

run "unknown_area" {
  command = plan
  variables { selector = "area/missing" }
  expect_failures = [output.launch]
}

run "wrong_area_for_app" {
  command = plan
  variables { selector = "app/other/twenty" }
  expect_failures = [output.launch]
}

run "malformed_selector" {
  command = plan
  variables { selector = "app/biz/twenty/extra" }
  expect_failures = [var.selector]
}

run "unknown_catalog_version" {
  command = plan
  variables {
    apps_catalog = { version = 2, apps = {}, dependencies = {} }
  }
  expect_failures = [var.apps_catalog]
}

run "unknown_dependency" {
  command = plan
  variables {
    apps_catalog = {
      version = 1
      apps = {
        twenty = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = ["biz_docker"], dependencies = ["missing"]
        }
      }
      dependencies = {}
    }
  }
  expect_failures = [var.apps_catalog]
}

run "unmapped_infrastructure" {
  command = plan
  variables { deployment_units = {} }
  expect_failures = [output.launch]
}

run "ordering_cycle" {
  command = plan
  variables {
    deployment_units = {
      base            = { root = "deployments/common/base", workspace = "synthetic-base", stage = 0, requires = ["biz_docker"] }
      biz_docker      = { root = "deployments/biz/docker", workspace = "synthetic-biz", stage = 1, requires = ["base"] }
      other_docker    = { root = "deployments/other/docker", workspace = "synthetic-other", stage = 1 }
      disabled_docker = { root = "deployments/biz/disabled", workspace = "synthetic-disabled", stage = 1 }
    }
  }
  expect_failures = [var.deployment_units]
}

run "dependency_only_infrastructure" {
  command = plan
  variables {
    selector = "app/biz/twenty"
    apps_catalog = {
      version = 1
      apps = {
        twenty = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = [], dependencies = ["shared"]
        }
      }
      dependencies = {
        shared = { infrastructure = ["base"], role = "synthetic", host_group = "synthetic" }
      }
    }
  }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && length(output.launch.stage1) == 0
    error_message = "Dependencies alone may supply the selected infrastructure."
  }
}

run "empty_infrastructure" {
  command = plan
  variables {
    selector = "app/biz/twenty"
    apps_catalog = {
      version = 1
      apps = {
        twenty = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = [], dependencies = []
        }
      }
      dependencies = {}
    }
  }
  expect_failures = [output.launch]
}

run "missing_selector" {
  command = plan
  variables { selector = "" }
  expect_failures = [var.selector]
}

run "independent_stage_one" {
  command = plan
  variables {
    selector = "app/biz/independent"
    apps_catalog = {
      version = 1
      apps = {
        independent = {
          area           = "biz", enabled = true, role = "synthetic", host_group = "synthetic"
          infrastructure = ["independent"], dependencies = []
        }
      }
      dependencies = {}
    }
    deployment_units = {
      independent = { root = "deployments/biz/independent", workspace = "synthetic", stage = 1 }
    }
  }
  assert {
    condition     = length(output.workspace_plan.stage0) == 0 && output.workspace_plan.stage1 == tolist(["synthetic"])
    error_message = "An empty stage must emit no workspace for plan dispatch."
  }
  assert {
    condition     = length(output.launch.stage0) == 0 && output.launch.stage1 == tolist(["independent"])
    error_message = "An independent stage 1 unit must allow an empty stage 0."
  }
}

run "unsupported_stage" {
  command = plan
  variables {
    deployment_units = {
      base            = { root = "deployments/common/base", workspace = "synthetic-base", stage = 0 }
      biz_docker      = { root = "deployments/biz/docker", workspace = "synthetic-biz", stage = 2 }
      other_docker    = { root = "deployments/other/docker", workspace = "synthetic-other", stage = 1 }
      disabled_docker = { root = "deployments/biz/disabled", workspace = "synthetic-disabled", stage = 1 }
    }
  }
  expect_failures = [var.deployment_units]
}

run "same_stage_catalog_dependency" {
  command = plan
  variables {
    deployment_units = {
      base            = { root = "deployments/common/base", workspace = "synthetic-base", stage = 1 }
      biz_docker      = { root = "deployments/biz/docker", workspace = "synthetic-biz", stage = 1 }
      other_docker    = { root = "deployments/other/docker", workspace = "synthetic-other", stage = 1 }
      disabled_docker = { root = "deployments/biz/disabled", workspace = "synthetic-disabled", stage = 1 }
    }
  }
  expect_failures = [output.launch]
}

run "terrakube_coordinate_boundaries" {
  command = plan
  variables {
    deployment_units = {
      base            = { root = "Root_01", workspace = "base-01", stage = 0 }
      biz_docker      = { root = "Infra_01/Biz-Docker", workspace = "biz-docker-01", stage = 1 }
      other_docker    = { root = "Other/Root_2", workspace = "other-docker", stage = 1 }
      disabled_docker = { root = "Disabled", workspace = "disabled", stage = 1 }
    }
  }
  assert {
    condition     = output.launch.stage0 == tolist(["base"]) && output.launch.stage1 == tolist(["biz_docker", "other_docker"])
    error_message = "Valid Terrakube roots must not be restricted to the deployments directory or lowercase paths."
  }
}

run "reject_hyphenated_unit_id" {
  command = plan
  variables {
    deployment_units = { bad-unit = { root = "Root", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_unit_id_starting_with_digit" {
  command = plan
  variables {
    deployment_units = { "1unit" = { root = "Root", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_unit_id_starting_with_underscore" {
  command = plan
  variables {
    deployment_units = { _unit = { root = "Root", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_uppercase_workspace" {
  command = plan
  variables {
    deployment_units = { unit = { root = "Root", workspace = "Workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_workspace_underscore" {
  command = plan
  variables {
    deployment_units = { unit = { root = "Root", workspace = "work_space", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_workspace_starting_with_digit" {
  command = plan
  variables {
    deployment_units = { unit = { root = "Root", workspace = "1workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_root_traversal" {
  command = plan
  variables {
    deployment_units = { unit = { root = "../Root", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_absolute_root" {
  command = plan
  variables {
    deployment_units = { unit = { root = "/Root", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}

run "reject_empty_root_segment" {
  command = plan
  variables {
    deployment_units = { unit = { root = "Root//Child", workspace = "workspace", stage = 0 } }
  }
  expect_failures = [var.deployment_units]
}
