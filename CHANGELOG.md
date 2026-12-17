# Changelog

Semantic versions. Every release lists its sandbox test result.

## 0.1.1 (2026-12-17)
- Missing Cache-Control headers are reported only for static apps that served 50 GB or more in 30 days (CloudWatch `AWS/AmplifyHosting` BytesDownloaded). SSR apps (WEB_COMPUTE) set headers in their framework and are skipped. New read action: `cloudwatch:GetMetricStatistics`.
- Sandbox test: **passed 2026-12-17** (ap-south-1): init, apply, re-plan with no changes, destroy, nothing tagged Project=kit-test left.

## 0.1.0 (2026-12-16)
- First release: a daily email of AWS Amplify Hosting waste: stale branches, non-production branches building on every push, apps on a large build machine, apps without Cache-Control headers. Report only; disable_stale_autobuild = true turns off auto-build and pull-request previews on stale branches. Nothing is ever deleted.
- Sandbox test: **passed 2026-12-16** (ap-south-1): init, apply, re-plan with no changes, destroy, nothing tagged Project=kit-test left. Against a real Amplify app: report-only changed nothing; with disable_stale_autobuild = true only the stale branch's auto-build and previews were turned off.
