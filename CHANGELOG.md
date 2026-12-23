# Changelog

Semantic versions. Every release lists its sandbox test result.

## Unreleased
- Tighter IAM: `amplify:ListBranches` and `amplify:ListJobs` are limited to this account's own apps instead of every resource. `amplify:ListApps` and `cloudwatch:GetMetricStatistics` stay on `*` because AWS defines no resource for them. No change to what the function can do.
- `report_emails` entries must look like email addresses, and `regions` entries like region codes: SNS and EventBridge only report a typo long after apply, when the confirmation mail never arrives. `schedule` must be a `cron(...)`, `rate(...)` or `at(...)` expression, and `owner` may not be blank.
- `terraform test` suite (plan only, no credentials, no resources, no cost): the default role carries only reads, publish and its own logs; opting in adds `amplify:UpdateBranch` scoped to this account's branches; the function's regions, stale window and report-only switch arrive as configured.
- README: the IAM row now lists the CloudWatch read the kit has made since v0.1.1, and the inputs table lists every variable with its default.
- `examples/basic` declares its own `required_version` and provider range, so it stands alone as a root module.
- Sandbox test: **not run** (no AWS account touched in this change).

## 0.1.1 (2026-12-17)
- Missing Cache-Control headers are reported only for static apps that served 50 GB or more in 30 days (CloudWatch `AWS/AmplifyHosting` BytesDownloaded). SSR apps (WEB_COMPUTE) set headers in their framework and are skipped. New read action: `cloudwatch:GetMetricStatistics`.
- Sandbox test: **passed 2026-12-17** (ap-south-1): init, apply, re-plan with no changes, destroy, nothing tagged Project=kit-test left.

## 0.1.0 (2026-12-16)
- First release: a daily email of AWS Amplify Hosting waste: stale branches, non-production branches building on every push, apps on a large build machine, apps without Cache-Control headers. Report only; disable_stale_autobuild = true turns off auto-build and pull-request previews on stale branches. Nothing is ever deleted.
- Sandbox test: **passed 2026-12-16** (ap-south-1): init, apply, re-plan with no changes, destroy, nothing tagged Project=kit-test left. Against a real Amplify app: report-only changed nothing; with disable_stale_autobuild = true only the stale branch's auto-build and previews were turned off.
