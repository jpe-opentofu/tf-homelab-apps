variables {
  apps_catalog = jsondecode(file("tests/fixtures/apps_catalog.json"))
  deployment_units = {
    example_database = { root = "example/database", workspace = "example-database", stage = 0 }
    example_app      = { root = "example/app", workspace = "example-app", stage = 1 }
    example_worker   = { root = "example/worker", workspace = "example-worker", stage = 1 }
    other_app        = { root = "other/app", workspace = "other-app", stage = 1 }
  }
}

run "shared_contract_all" {
  command = plan
  variables { selector = "all" }
  assert {
    condition     = output.workspace_plan.stage0 == tolist(["example-database"]) && output.workspace_plan.stage1 == tolist(["example-app", "example-worker", "other-app"]) && issensitive(output.workspace_plan)
    error_message = "Workspace selection must preserve ordering, deduplicate dependencies, and remain sensitive."
  }
  assert {
    condition     = output.launch.stage0 == tolist(["example_database"]) && output.launch.stage1 == tolist(["example_app", "example_worker", "other_app"])
    error_message = "All must include every enabled app unit and deduplicate shared dependencies."
  }
}

run "shared_contract_area" {
  command = plan
  variables { selector = "area/example_area" }
  assert {
    condition     = output.workspace_plan.stage0 == tolist(["example-database"]) && output.workspace_plan.stage1 == tolist(["example-app", "example-worker"])
    error_message = "Area workspace selection must exclude other-area workspaces."
  }
  assert {
    condition     = output.launch.stage0 == tolist(["example_database"]) && output.launch.stage1 == tolist(["example_app", "example_worker"])
    error_message = "An area must exclude other-area units and disabled apps."
  }
}

run "shared_contract_app" {
  command = plan
  variables { selector = "app/example_area/example_app" }
  assert {
    condition     = output.workspace_plan.stage0 == tolist(["example-database"]) && output.workspace_plan.stage1 == tolist(["example-app"])
    error_message = "App workspace selection must include only its whole workspace and dependency."
  }
  assert {
    condition     = output.launch.stage0 == tolist(["example_database"]) && output.launch.stage1 == tolist(["example_app"])
    error_message = "An app must select its unit and dependency only."
  }
}

run "shared_contract_disabled_app" {
  command = plan
  variables { selector = "app/example_area/example_optional" }
  expect_failures = [output.launch]
}
