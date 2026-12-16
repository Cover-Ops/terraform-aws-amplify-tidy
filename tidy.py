"""CoverOps kit aws-amplify-tidy: a daily report of AWS Amplify Hosting waste.

Reports: stale branches (not production, auto-build on, no build for STALE_DAYS), other non-production
branches that build on every push, apps on a large build machine, apps without Cache-Control headers.
Env: TOPIC_ARN, REGIONS (comma-separated), STALE_DAYS, DISABLE ("true" = turn off auto-build and
pull-request previews on stale branches). Nothing is ever deleted.
"""
import datetime
import os

import boto3


def _all(call, key, **kw):
    out, token = [], None
    while True:
        res = call(**kw, **({"nextToken": token} if token else {}))
        out += res.get(key, [])
        token = res.get("nextToken")
        if not token:
            return out


def find_waste(client, now, stale_days):
    w = {"stale": [], "autobuild_nonprod": [], "large_build": [], "no_cache": []}
    since = now - datetime.timedelta(days=stale_days)
    for app in _all(client.list_apps, "apps", maxResults=100):
        app_id, name = app["appId"], app.get("name", app["appId"])
        prod = (app.get("productionBranch") or {}).get("branchName")
        compute = (app.get("jobConfig") or {}).get("buildComputeType", "STANDARD_8GB")
        if compute != "STANDARD_8GB":
            w["large_build"].append((app_id, name, compute))
        if "cache-control" not in (app.get("customHeaders") or "").lower():
            w["no_cache"].append((app_id, name))
        for b in _all(client.list_branches, "branches", appId=app_id, maxResults=50):
            branch = b["branchName"]
            if b.get("stage") == "PRODUCTION" or branch == prod or not b.get("enableAutoBuild"):
                continue
            jobs = client.list_jobs(appId=app_id, branchName=branch, maxResults=1).get("jobSummaries", [])
            last = jobs[0]["startTime"] if jobs else None
            # A branch made inside the window has not had the chance to build: never stale.
            created = b.get("createTime")
            old = created is not None and created < since
            w["stale" if old and (last is None or last < since) else "autobuild_nonprod"].append((app_id, name, branch))
    return w


def tidy(client, now, stale_days, disable):
    """Finds the waste; with disable, turns off auto-build and previews on stale branches. Returns (waste, changed)."""
    w = find_waste(client, now, stale_days)
    changed = []
    if disable:
        for app_id, name, branch in w["stale"]:
            client.update_branch(appId=app_id, branchName=branch, enableAutoBuild=False, enablePullRequestPreview=False)
            changed.append((app_id, name, branch))
    return w, changed


def report(region, w, changed, stale_days):
    lines = []
    if w["stale"]:
        lines.append(f"Stale branches (auto-build on, no build in {stale_days} days):")
        lines += [f"  {n} / {b}" + ("  -> auto-build and previews turned off" if (a, n, b) in changed else "") for a, n, b in w["stale"]]
    if w["autobuild_nonprod"]:
        lines.append("Non-production branches that build on every push (build them on merge instead?):")
        lines += [f"  {n} / {b}" for _, n, b in w["autobuild_nonprod"]]
    if w["large_build"]:
        lines.append("Apps on a larger build machine (STANDARD_8GB is 1 US cent a minute, LARGE 2.5, XLARGE 10):")
        lines += [f"  {n}: {c}" for _, n, c in w["large_build"]]
    if w["no_cache"]:
        lines.append("Apps with no Cache-Control header (browsers and the CDN re-fetch assets):")
        lines += [f"  {n}" for _, n in w["no_cache"]]
    return [f"== {region} =="] + lines if lines else []


def handler(event, context):
    now = datetime.datetime.now(datetime.timezone.utc)
    stale_days = int(os.environ.get("STALE_DAYS", "30"))
    disable = os.environ.get("DISABLE") == "true"
    body, failed = [], []
    for region in [r for r in os.environ["REGIONS"].split(",") if r]:
        try:
            w, changed = tidy(boto3.client("amplify", region_name=region), now, stale_days, disable)
            body += report(region, w, changed, stale_days)
        except Exception as e:  # one region failing must not hide the others
            failed.append(f"{region}: {e}")
    if failed:
        body += ["Could not read:"] + [f"  {f}" for f in failed]
    if body:
        boto3.client("sns").publish(TopicArn=os.environ["TOPIC_ARN"], Subject="Amplify tidy report",
                                    Message="\n".join(body + ["", "From the CoverOps aws-amplify-tidy kit. Nothing is ever deleted."]))
    return {"lines": len(body), "failed": len(failed)}
