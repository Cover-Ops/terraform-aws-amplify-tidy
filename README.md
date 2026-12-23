# AWS Amplify tidy report

A CoverOps Marketplace kit. Amplify builds every branch on every push, and the preview branch made "for a week" keeps its build hook, its backend and its bill. Every morning this kit emails the Amplify Hosting waste in your account: **stale branches**, **non-production branches building on every push**, **apps on a larger build machine** and **apps without cache headers**. It reports by default; it can **turn off auto-build and pull-request previews on stale branches** if you switch that on, and it **never deletes anything**. Terraform ≥ 1.6 or OpenTofu ≥ 1.6, AWS provider 6.x. Apache 2.0.

> Status: **v0.1.1, tested on 2026-12-17**: applied, re-planned with no changes and destroyed on a sandbox AWS account (ap-south-1), nothing left behind. v0.1.0 was also run against a real Amplify app: the report listed its stale branch, and with the switch on only that branch's auto-build and previews were turned off. Run `terraform plan` before you apply it to your account.

## What it creates

| Resource | Why | Cost |
|---|---|---|
| Lambda function (Python, arm64, 128 MB) | Reads your Amplify apps, branches and their latest build; turns off auto-build on stale branches only if you opt in | Free tier (one short run a day) |
| IAM role: `amplify:ListApps`, `amplify:ListBranches`, `amplify:ListJobs` and `cloudwatch:GetMetricStatistics` (to see how much each app serves); `amplify:UpdateBranch` only with `disable_stale_autobuild = true` | Least privilege: the Amplify reads and the write are limited to this account's own apps and branches, and there is no delete permission at all | Free |
| SNS topic + email subscription per address | Delivers the report | Free tier |
| EventBridge Scheduler schedule, daily 09:00 IST | Runs it | Free |
| CloudWatch log group, 30 days | Each run's report | Free tier |

**Estimated monthly cost: ₹0** (estimate, at AWS list prices: inside the free tiers). The saving is the build minutes stale and over-eager branches stop using: 1 US cent a minute on the standard machine, 2.5 on LARGE, 10 on XLARGE.

## Mandatory tags
Everything the kit creates carries `Project`, `Environment`, `Owner`, `CostCentre`, `ManagedBy` and `Kit`.

## What counts as stale
A branch that is **not** the app's production branch (stage PRODUCTION or the app's production branch), has **auto-build on**, and has had **no build for `stale_days`** (default 30). Production branches are never listed as stale and never changed, however quiet.

## Before you apply
- Keep `disable_stale_autobuild = false` at first and read a few reports.
- When on, stale branches get `enableAutoBuild = false` and `enablePullRequestPreview = false`. The branch, its last deployment and its backend stay. Delete a branch in the Amplify console when nobody needs it; that removes its backend too.
- Confirm the AWS subscription email for each address in `report_emails`.

## Use

```hcl
module "amplify_tidy" {
  source = "github.com/Cover-Ops/terraform-aws-amplify-tidy?ref=v0.1.1"

  project                 = "acme"
  environment             = "production"
  owner                   = "platform@acme.example"
  report_emails           = ["platform@acme.example"]
  regions                 = ["ap-south-1"]
  disable_stale_autobuild = false
}
```

## Inputs

| Name | Description | Default |
|---|---|---|
| `project` | Short name of the product or company, used in names and the Project tag (lowercase, digits, hyphens). | required |
| `environment` | Which environment this is: production, staging or development. | required |
| `owner` | Who answers for spend on what this kit manages: a team or a person's email. Goes in the Owner tag. | required |
| `report_emails` | Who gets the daily report. Each address must confirm the AWS subscription email once. | required |
| `cost_centre` | Cost centre or budget line for the CostCentre tag, e.g. engineering. | `engineering` |
| `regions` | Regions to check, e.g. `["ap-south-1", "ap-south-2"]`. `[]` means the region the kit is applied in. | `[]` |
| `stale_days` | Days without a build before a non-production branch with auto-build on is stale (7-365). | `30` |
| `disable_stale_autobuild` | Turn off auto-build and pull-request previews on stale branches. `false` only reports. | `false` |
| `schedule` | When the report runs (EventBridge Scheduler expression, Asia/Kolkata time). | `cron(0 9 * * ? *)` |
| `extra_tags` | More tags to add to everything this kit creates. | `{}` |

## Outputs
`tags`, `function_name`, `report_topic_arn`.

## Test it offline
- `python test_tidy.py` (or `pytest`) checks what is listed and that nothing is changed unless the switch is on.
- `terraform test` checks the Terraform side the same way: no AWS credentials, no resources, no cost. It asserts that the default role cannot change or delete a branch, and that opting in adds `amplify:UpdateBranch` limited to this account's branches and nothing else.
