# CoverOps Marketplace kit: AWS Amplify tidy report.
# Every morning an email lists Amplify Hosting waste: stale branches that still build on every push,
# non-production branches building on every push, apps on a large build machine, and apps without
# Cache-Control headers. Report only by default; with disable_stale_autobuild = true it turns off
# auto-build and pull-request previews on stale branches. Nothing is ever deleted. Apache 2.0.

data "aws_caller_identity" "this" {}
data "aws_partition" "this" {}
data "aws_region" "this" {}

locals {
  tags = merge(var.extra_tags, {
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    CostCentre  = var.cost_centre
    ManagedBy   = "terraform"
    Kit         = "coverops/aws-amplify-tidy"
  })
  name    = "${var.project}-${var.environment}-amplify-tidy"
  regions = length(var.regions) > 0 ? var.regions : [data.aws_region.this.region]
}

resource "aws_sns_topic" "report" {
  name = local.name
  tags = local.tags
}

resource "aws_sns_topic_subscription" "email" {
  for_each  = toset(var.report_emails)
  topic_arn = aws_sns_topic.report.arn
  protocol  = "email"
  endpoint  = each.value
}

data "archive_file" "fn" {
  type        = "zip"
  source_file = "${path.module}/tidy.py"
  output_path = "${path.root}/.terraform/amplify-tidy.zip"
}

resource "aws_cloudwatch_log_group" "fn" {
  name              = "/aws/lambda/${local.name}"
  retention_in_days = 30
  tags              = local.tags
}

data "aws_iam_policy_document" "fn_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "fn" {
  name               = local.name
  assume_role_policy = data.aws_iam_policy_document.fn_trust.json
  tags               = local.tags
}

data "aws_iam_policy_document" "fn" {
  # Amplify reads, limited to this account's own apps and branches.
  statement {
    sid       = "ReadAmplify"
    actions   = ["amplify:ListBranches", "amplify:ListJobs"]
    resources = ["arn:${data.aws_partition.this.partition}:amplify:*:${data.aws_caller_identity.this.account_id}:apps/*"]
  }

  # amplify:ListApps and cloudwatch:GetMetricStatistics take no resource, so AWS requires "*".
  statement {
    sid       = "ReadAccountWide"
    actions   = ["amplify:ListApps", "cloudwatch:GetMetricStatistics"]
    resources = ["*"]
  }

  # Only when you opt in: turn off auto-build and previews on stale branches. No delete permission at all.
  dynamic "statement" {
    for_each = var.disable_stale_autobuild ? [1] : []
    content {
      sid       = "StopStaleAutoBuild"
      actions   = ["amplify:UpdateBranch"]
      resources = ["arn:${data.aws_partition.this.partition}:amplify:*:${data.aws_caller_identity.this.account_id}:apps/*/branches/*"]
    }
  }

  statement {
    sid       = "SendReport"
    actions   = ["sns:Publish"]
    resources = [aws_sns_topic.report.arn]
  }

  statement {
    sid       = "OwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.fn.arn}:*"]
  }
}

resource "aws_iam_role_policy" "fn" {
  name   = "amplify-tidy"
  role   = aws_iam_role.fn.id
  policy = data.aws_iam_policy_document.fn.json
}

resource "aws_lambda_function" "fn" {
  function_name    = local.name
  role             = aws_iam_role.fn.arn
  runtime          = "python3.13"
  architectures    = ["arm64"]
  handler          = "tidy.handler"
  filename         = data.archive_file.fn.output_path
  source_code_hash = data.archive_file.fn.output_base64sha256
  memory_size      = 128
  timeout          = 300

  environment {
    variables = {
      TOPIC_ARN  = aws_sns_topic.report.arn
      REGIONS    = join(",", local.regions)
      STALE_DAYS = tostring(var.stale_days)
      DISABLE    = tostring(var.disable_stale_autobuild)
    }
  }

  tags       = local.tags
  depends_on = [aws_cloudwatch_log_group.fn, aws_iam_role_policy.fn]
}

data "aws_iam_policy_document" "scheduler_trust" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [data.aws_caller_identity.this.account_id]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${local.name}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_trust.json
  tags               = local.tags
}

resource "aws_iam_role_policy" "scheduler" {
  name = "invoke"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "lambda:InvokeFunction", Resource = aws_lambda_function.fn.arn }]
  })
}

# Schedules cannot carry tags; their group can.
resource "aws_scheduler_schedule_group" "this" {
  name = local.name
  tags = local.tags
}

resource "aws_scheduler_schedule" "daily" {
  name                         = "daily"
  group_name                   = aws_scheduler_schedule_group.this.name
  schedule_expression          = var.schedule
  schedule_expression_timezone = "Asia/Kolkata"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.fn.arn
    role_arn = aws_iam_role.scheduler.arn
    retry_policy {
      maximum_event_age_in_seconds = 3600
      maximum_retry_attempts       = 2
    }
  }
}
