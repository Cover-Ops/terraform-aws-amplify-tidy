# Offline check of what the kit reports and changes: python test_tidy.py (or pytest)
import datetime
import sys
import types

sys.modules.setdefault("boto3", types.SimpleNamespace(client=None))
from tidy import find_waste, tidy  # noqa: E402

NOW = datetime.datetime(2026, 12, 16, tzinfo=datetime.timezone.utc)


def ago(days):
    return NOW - datetime.timedelta(days=days)


class Stub:
    """Answers like boto3's amplify client; records update_branch calls."""

    def __init__(self, apps, branches, jobs):
        self.apps, self.branches, self.jobs, self.updates = apps, branches, jobs, []

    def list_apps(self, **kw):
        return {"apps": self.apps}

    def list_branches(self, appId, **kw):
        return {"branches": self.branches.get(appId, [])}

    def list_jobs(self, appId, branchName, **kw):
        return {"jobSummaries": [{"startTime": t} for t in self.jobs.get((appId, branchName), [])]}

    def update_branch(self, **kw):
        self.updates.append(kw)


class CW:
    """Answers like boto3's cloudwatch client: GB served per app."""

    GB = {"a1": 80, "a2": 500, "a3": 2, "a4": 900}

    def get_metric_statistics(self, Dimensions, **kw):
        return {"Datapoints": [{"Sum": self.GB[Dimensions[0]["Value"]] * 1e9}]}


def stub():
    apps = [
        {"appId": "a1", "name": "client-portal", "productionBranch": {"branchName": "main"}, "customHeaders": "",
         "jobConfig": {"buildComputeType": "LARGE_16GB"}},
        {"appId": "a2", "name": "landing", "customHeaders": "customHeaders:\n  - pattern: '**/*'\n    headers:\n      - key: Cache-Control"},
        {"appId": "a3", "name": "quiet-site", "customHeaders": ""},
        {"appId": "a4", "name": "next-ssr", "platform": "WEB_COMPUTE", "customHeaders": ""},
    ]
    branches = {
        "a1": [
            {"branchName": "main", "stage": "PRODUCTION", "enableAutoBuild": True},
            {"branchName": "feature-old", "stage": "DEVELOPMENT", "enableAutoBuild": True, "createTime": ago(60)},
            {"branchName": "feature-new", "stage": "DEVELOPMENT", "enableAutoBuild": True, "createTime": ago(60)},
            {"branchName": "feature-off", "stage": "DEVELOPMENT", "enableAutoBuild": False, "createTime": ago(60)},
            {"branchName": "just-made", "stage": "DEVELOPMENT", "enableAutoBuild": True, "createTime": ago(0)},
        ],
        "a2": [{"branchName": "release", "stage": "PRODUCTION", "enableAutoBuild": True}],
    }
    jobs = {("a1", "main"): [ago(90)], ("a1", "feature-old"): [ago(45)], ("a1", "feature-new"): [ago(2)], ("a2", "release"): [ago(200)]}
    return Stub(apps, branches, jobs)


def test_find_waste():
    w = find_waste(stub(), NOW, 30, CW())
    assert w["stale"] == [("a1", "client-portal", "feature-old")], "production branches are never stale, however quiet"
    assert w["autobuild_nonprod"] == [("a1", "client-portal", "feature-new"), ("a1", "client-portal", "just-made")], "a branch made today is not stale"
    assert w["large_build"] == [("a1", "client-portal", "LARGE_16GB")]
    assert w["no_cache"] == [("a1", "client-portal")], "headers set, too little traffic (a3) and SSR (a4) are not reported"


class DeniedCW:
    def get_metric_statistics(self, **kw):
        raise RuntimeError("AccessDenied")


def test_metric_error_skips_only_the_cache_check():
    s = stub()
    w, _ = tidy(s, NOW, 30, disable=True, cw=DeniedCW())
    assert w["no_cache"] == [] and w["stale"] == [("a1", "client-portal", "feature-old")]
    assert len(s.updates) == 1, "the stale-branch switch still runs"


def test_report_only_changes_nothing():
    s = stub()
    tidy(s, NOW, 30, disable=False)
    assert s.updates == []


def test_switch_on_stops_auto_build_on_stale_branches_only():
    s = stub()
    tidy(s, NOW, 30, disable=True)
    assert s.updates == [{"appId": "a1", "branchName": "feature-old", "enableAutoBuild": False, "enablePullRequestPreview": False}]


if __name__ == "__main__":
    for name, fn in list(globals().items()):
        if name.startswith("test_"):
            fn()
    print("ok")
