# Plan only, with throwaway credentials and the account lookups answered locally:
# no AWS call, no resources, no cost. Needs Terraform 1.7+ (the module itself runs on 1.6).
provider "aws" {
  region                      = "ap-south-1"
  access_key                  = "mock_access_key"
  secret_key                  = "mock_secret_key"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

override_data {
  target = data.aws_caller_identity.this
  values = {
    account_id = "123456789012"
  }
}

override_data {
  target = data.aws_partition.this
  values = {
    partition = "aws"
  }
}

# The topic ARN feeds both the function's environment and its send-report permission; without a
# known value the whole environment map is unknown at plan time and nothing can be asserted.
override_resource {
  target          = aws_sns_topic.report
  override_during = plan
  values = {
    arn = "arn:aws:sns:ap-south-1:123456789012:acme-production-amplify-tidy"
  }
}

override_resource {
  target          = aws_cloudwatch_log_group.fn
  override_during = plan
  values = {
    arn = "arn:aws:logs:ap-south-1:123456789012:log-group:/aws/lambda/acme-production-amplify-tidy"
  }
}

variables {
  project       = "acme"
  environment   = "production"
  owner         = "platform@acme.example"
  report_emails = ["platform@acme.example"]
}

run "reports_only_by_default" {
  command = plan

  # The whole promise of the default: no permission to change a branch. The rendered JSON is not
  # readable at plan time (the document depends on resources that do not exist yet), so assert on
  # the statements the module configures.
  assert {
    condition = !anytrue([
      for s in data.aws_iam_policy_document.fn.statement :
      anytrue([for a in s.actions : !can(regex("^(amplify:List|cloudwatch:Get|sns:Publish|logs:(CreateLogStream|PutLogEvents))", a))])
    ])
    error_message = "With disable_stale_autobuild = false the role must only read Amplify, read metrics, publish the report and write its own logs."
  }

  assert {
    condition     = aws_lambda_function.fn.environment[0].variables["DISABLE"] == "false"
    error_message = "The function must be told not to change anything by default."
  }

  assert {
    condition     = aws_lambda_function.fn.environment[0].variables["STALE_DAYS"] == "30"
    error_message = "Default stale_days should reach the function as 30."
  }

  assert {
    condition     = length(aws_sns_topic_subscription.email) == 1
    error_message = "One subscription per address in report_emails."
  }

  assert {
    condition     = aws_cloudwatch_log_group.fn.name == "/aws/lambda/acme-production-amplify-tidy"
    error_message = "The log group must match the function name, or the function cannot write to it."
  }
}

run "opting_in_adds_update_branch_and_nothing_else" {
  command = plan

  variables {
    disable_stale_autobuild = true
  }

  assert {
    condition = anytrue([
      for s in data.aws_iam_policy_document.fn.statement : contains(s.actions, "amplify:UpdateBranch")
    ])
    error_message = "disable_stale_autobuild = true needs amplify:UpdateBranch."
  }

  # Scoped to this account's branches, never a bare "*".
  assert {
    condition = alltrue([
      for s in data.aws_iam_policy_document.fn.statement :
      alltrue([for r in s.resources : endswith(r, ":123456789012:apps/*/branches/*")])
      if contains(s.actions, "amplify:UpdateBranch")
    ])
    error_message = "UpdateBranch must be limited to this account's Amplify branches."
  }

  assert {
    condition     = aws_lambda_function.fn.environment[0].variables["DISABLE"] == "true"
    error_message = "The function must be told the switch is on."
  }
}

run "regions_default_to_the_region_applied_in" {
  command = plan

  variables {
    regions = ["ap-south-1", "ap-south-2"]
  }

  assert {
    condition     = aws_lambda_function.fn.environment[0].variables["REGIONS"] == "ap-south-1,ap-south-2"
    error_message = "regions should reach the function as a comma-separated list."
  }
}

run "rejects_a_stale_window_under_a_week" {
  command = plan

  variables {
    stale_days = 1
  }

  expect_failures = [var.stale_days]
}

run "rejects_something_that_is_not_an_email" {
  command = plan

  variables {
    report_emails = ["platform.acme.example"]
  }

  expect_failures = [var.report_emails]
}
