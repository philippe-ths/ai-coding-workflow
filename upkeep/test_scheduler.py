"""Quota gates and the scheduled-slot gate, against a sandbox state dir."""
import calendar
import contextlib
import fcntl
import io
import json
import os
import shutil
import subprocess
import tempfile
import time
import unittest

STATE = tempfile.mkdtemp()
os.environ["AIW_UPKEEP_HOME"] = STATE
import scheduler  # noqa: E402

DAY = 86400
T = int(time.mktime((2026, 10, 1, 22, 0, 30, 0, 0, -1)))  # a Thursday, 22:00:30 local


def snapshot(week_used, five_used, saved=T - 3600, week_resets=T + 3 * DAY, five_resets=T + 3600):
    with open(os.path.join(STATE, "quota.json"), "w") as fh:
        json.dump({"saved_at": saved, "rate_limits": {
            "seven_day": {"used_percentage": week_used, "resets_at": week_resets},
            "five_hour": {"used_percentage": five_used, "resets_at": five_resets}}}, fh)


class QuotaGates(unittest.TestCase):
    def test_no_snapshot_fails(self):
        try:
            os.remove(os.path.join(STATE, "quota.json"))
        except FileNotFoundError:
            pass
        self.assertEqual(scheduler.quota_gates(T), (False, {"reason": "no usable quota snapshot"}))

    def test_snapshot_with_a_null_field_fails_without_crashing(self):
        snapshot(week_used=None, five_used=10)
        self.assertEqual(scheduler.quota_gates(T), (False, {"reason": "no usable quota snapshot"}))

    def test_under_pace_with_room_passes(self):
        snapshot(week_used=50, five_used=20)  # 4 days elapsed: pace 57.1
        self.assertTrue(scheduler.quota_gates(T)[0])

    def test_ahead_of_pace_fails(self):
        snapshot(week_used=60, five_used=20)
        ok, d = scheduler.quota_gates(T)
        self.assertFalse(ok)
        self.assertEqual(d["reason"], "weekly use is ahead of pace")

    def test_full_session_window_fails_until_it_resets(self):
        snapshot(week_used=10, five_used=70)
        self.assertFalse(scheduler.quota_gates(T)[0])
        snapshot(week_used=10, five_used=70, five_resets=T - 60)
        self.assertTrue(scheduler.quota_gates(T)[0])

    def test_snapshot_from_previous_week_fails(self):
        snapshot(week_used=0, five_used=0, saved=T - 5 * DAY)
        self.assertFalse(scheduler.quota_gates(T)[0])


class ScheduledSlot(unittest.TestCase):
    def test_missed_night_is_skipped(self):
        rec, chosen = scheduler.decide(T + 3600, scheduled=True)  # 23:00
        self.assertIsNone(chosen)
        self.assertIn("night is skipped", rec["stopped"])

    def test_a_late_start_means_the_machine_was_asleep_at_22(self):
        rec, chosen = scheduler.decide(T + 89, scheduled=True)  # 22:01:59, as on 2026-10-02
        self.assertIsNone(chosen)
        self.assertIn("asleep then", rec["stopped"])

    def test_weekend_is_skipped(self):
        rec, chosen = scheduler.decide(T + 2 * DAY, scheduled=True)  # Saturday
        self.assertIsNone(chosen)


class Candidates(unittest.TestCase):
    def test_iso_dates_are_utc_in_summer_and_winter(self):
        self.assertEqual(scheduler.iso_epoch("2026-07-01T00:00:00Z"), 1782864000)
        self.assertEqual(scheduler.iso_epoch("2026-12-01T00:00:00Z"), 1796083200)

    def test_sdk_sessions_are_not_the_human_working(self):
        d = tempfile.mkdtemp()
        for name, entry in (("human.jsonl", "cli"), ("desktop.jsonl", "claude-desktop"), ("bot.jsonl", "sdk-cli")):
            with open(os.path.join(d, name), "w") as fh:
                fh.write(json.dumps({"cwd": "/x", "entrypoint": entry}) + "\n")
        origins = {n: scheduler.session_origin(os.path.join(d, n))[1] for n in os.listdir(d)}
        counted = {n for n, e in origins.items() if e and not e.startswith("sdk")}
        self.assertEqual(counted, {"human.jsonl", "desktop.jsonl"})

    def test_ranking_counts_only_issues_upkeep_would_pick(self):
        repo = tempfile.mkdtemp()
        os.makedirs(os.path.join(repo, ".claude", "skills", "aiw-upkeep"))
        open(os.path.join(repo, "ai-workflow.md"), "w").close()
        open(os.path.join(repo, ".claude", "skills", "aiw-upkeep", "SKILL.md"), "w").close()
        day0 = "2026-09-21T22:15:00Z"
        issue = lambda n, labels=(), prs=(): {"number": n, "createdAt": day0,
                                             "labels": [{"name": l} for l in ("aiw:upkeep",) + labels],
                                             "closedByPullRequestsReferences": list(prs)}
        replies = {
            "pr list --state open": [],
            "issue list": [issue(1), issue(2, ("aiw:direction",)), issue(3, prs=[{"number": 9}]), issue(4)],
            "pr list --state closed": [{"mergedAt": None, "closingIssuesReferences": [{"number": 4}]}],
        }
        def fake_gh(_repo, args):
            return next(v for k, v in replies.items() if " ".join(args).startswith(k))
        real_gh, real_sh = scheduler.gh_json, scheduler.sh
        scheduler.gh_json, scheduler.sh = fake_gh, lambda *a, **k: ""
        try:
            got = scheduler.assess(repo, calendar.timegm((2026, 10, 1, 22, 15, 0)))
        finally:
            scheduler.gh_json, scheduler.sh = real_gh, real_sh
        self.assertEqual(got, {"issues": 1, "issue_days": 10.0})


class StopReasons(unittest.TestCase):
    def test_a_project_in_use_is_skipped(self):
        snapshot(week_used=10, five_used=10)
        repo = tempfile.mkdtemp()
        open(os.path.join(repo, "ai-workflow.md"), "w").close()
        real = (scheduler.recent_repos, scheduler.side_findings)
        scheduler.recent_repos = lambda t: {repo: t - 60}
        scheduler.side_findings = lambda r: {}
        try:
            rec, chosen = scheduler.decide(T, scheduled=True)
        finally:
            scheduler.recent_repos, scheduler.side_findings = real
        self.assertIsNone(chosen)
        self.assertIn("in use", rec["skipped"][repo])

    def test_unreachable_github_is_not_reported_as_an_empty_queue(self):
        snapshot(week_used=10, five_used=10)
        real = (scheduler.recent_repos, scheduler.assess, scheduler.side_findings)
        repo = tempfile.mkdtemp()
        open(os.path.join(repo, "ai-workflow.md"), "w").close()
        scheduler.recent_repos = lambda t: {repo: t - 3600}
        scheduler.assess = lambda r, t: {"skip": "could not read GitHub: gh pr list: error connecting to api.github.com"}
        scheduler.side_findings = lambda r: None
        try:
            rec, chosen = scheduler.decide(T, scheduled=True)
        finally:
            scheduler.recent_repos, scheduler.assess, scheduler.side_findings = real
        self.assertIsNone(chosen)
        self.assertEqual(rec["stopped"], "could not read GitHub for 1 project(s)")
        self.assertNotIn("findings", rec)

    def test_an_excluded_project_is_skipped_before_github_is_read(self):
        repo, other = tempfile.mkdtemp(), tempfile.mkdtemp()
        for r in (repo, other):
            os.makedirs(os.path.join(r, ".claude", "skills", "aiw-upkeep"))
            open(os.path.join(r, "ai-workflow.md"), "w").close()
            open(os.path.join(r, ".claude", "skills", "aiw-upkeep", "SKILL.md"), "w").close()
        scheduler.EXCLUDED.write_text(f"/elsewhere\n{repo}\n")
        def offline(*a, **k):
            raise RuntimeError("gh read")
        real = scheduler.sh
        scheduler.sh = offline
        try:
            got, kept = scheduler.assess(repo, T), scheduler.assess(other, T)
        finally:
            scheduler.sh = real
            scheduler.EXCLUDED.unlink()
        self.assertEqual(got, {"skip": "excluded by the human"})
        self.assertIn("gh read", kept["skip"])

    def test_a_multi_line_gh_error_is_logged_on_one_line(self):
        repo = tempfile.mkdtemp()
        os.makedirs(os.path.join(repo, ".claude", "skills", "aiw-upkeep"))
        open(os.path.join(repo, "ai-workflow.md"), "w").close()
        open(os.path.join(repo, ".claude", "skills", "aiw-upkeep", "SKILL.md"), "w").close()
        def offline(*a, **k):
            raise RuntimeError("gh pr list: error connecting to api.github.com\ncheck your internet connection")
        real = scheduler.sh
        scheduler.sh = offline
        try:
            got = scheduler.assess(repo, T)
        finally:
            scheduler.sh = real
        self.assertNotIn("\n", got["skip"])


MODE_SH = """#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
echo "$1" >> .claude/calls
[ -f .claude/fail-$1 ] && exit 1
[ -f .claude/dirty-$1 ] && touch stray.bak
if [ "$1" = build ]; then mv .claude/skills-off/aiw-upkeep .claude/skills/aiw-upkeep; fi
if [ "$1" = work ]; then mv .claude/skills/aiw-upkeep .claude/skills-off/aiw-upkeep; fi
echo "$1" > .claude/mode
"""


def work_mode_project():
    repo = tempfile.mkdtemp()
    for d in (".claude/skills", ".claude/skills-off/aiw-upkeep", "scripts"):
        os.makedirs(os.path.join(repo, d))
    open(os.path.join(repo, ".claude/skills-off/aiw-upkeep/SKILL.md"), "w").close()
    with open(os.path.join(repo, ".claude/mode"), "w") as fh:
        fh.write("work\n")
    with open(os.path.join(repo, "scripts/mode.sh"), "w") as fh:
        fh.write(MODE_SH)
    os.chmod(os.path.join(repo, "scripts/mode.sh"), 0o755)
    with open(os.path.join(repo, ".gitignore"), "w") as fh:
        fh.write(".claude/\n")
    import subprocess
    for cmd in (["git", "init", "-q", "-b", "main"], ["git", "add", "-A"],
                ["git", "-c", "user.email=t@t", "-c", "user.name=t", "commit", "-q", "-m", "init"]):
        subprocess.run(cmd, cwd=repo, check=True)
    return repo


def read(repo, name):
    with open(os.path.join(repo, name)) as fh:
        return fh.read().split()


class WorkMode(unittest.TestCase):
    def setUp(self):
        scheduler.PENDING.unlink(missing_ok=True)

    def test_a_parked_project_is_recognised(self):
        self.assertTrue(scheduler.in_work_mode(work_mode_project()))

    def test_the_run_happens_in_build_and_work_mode_is_restored(self):
        repo = work_mode_project()
        seen = {}
        def run():
            seen["mode"] = read(repo, ".claude/mode")[0]
            return {"outcome": "finished"}
        out = scheduler.run_in_build_mode(repo, run, {})
        self.assertEqual(seen["mode"], "build")
        self.assertEqual(read(repo, ".claude/calls"), ["build", "work"])
        self.assertEqual(read(repo, ".claude/mode"), ["work"])
        self.assertNotIn("mode_restore", out)
        self.assertNotIn("tree_changed", out)
        self.assertFalse(scheduler.PENDING.exists())

    def test_work_mode_is_restored_and_logged_when_the_run_crashes(self):
        repo = work_mode_project()
        def run():
            raise RuntimeError("boom")
        out = scheduler.run_in_build_mode(repo, run, {})
        self.assertEqual(read(repo, ".claude/mode"), ["work"])
        self.assertIn("boom", out["outcome"])

    def test_a_killed_run_is_repaired_by_the_next_invocation(self):
        repo = work_mode_project()
        scheduler.switch_mode(repo, "build")
        scheduler.set_pending(repo, True)
        self.assertEqual(scheduler.repair_pending({}, T), [{"repo": repo, "restored": True}])
        self.assertEqual(read(repo, ".claude/mode"), ["work"])
        self.assertEqual(scheduler.pending(), [])

    def test_a_repair_sees_through_a_marker_written_last(self):
        repo = work_mode_project()
        scheduler.switch_mode(repo, "build")
        with open(os.path.join(repo, ".claude/mode"), "w") as fh:
            fh.write("work\n")  # killed after the skills moved, before the marker was written
        scheduler.set_pending(repo, True)
        self.assertEqual(scheduler.repair_pending({}, T)[0].get("restored"), True)
        self.assertTrue(os.path.isfile(os.path.join(repo, ".claude/skills-off/aiw-upkeep/SKILL.md")))

    def test_a_repair_waits_while_the_project_is_in_use(self):
        repo = work_mode_project()
        scheduler.switch_mode(repo, "build")
        scheduler.set_pending(repo, True)
        got = scheduler.repair_pending({repo: T - 60}, T)
        self.assertIn("in use", got[0]["error"])
        self.assertEqual(read(repo, ".claude/mode"), ["build"])
        self.assertEqual(scheduler.pending(), [repo])
        scheduler.set_pending(repo, False)

    def test_one_pending_repair_does_not_overwrite_another(self):
        scheduler.set_pending("/x", True)
        scheduler.set_pending("/y", True)
        self.assertEqual(scheduler.pending(), ["/x", "/y"])
        scheduler.set_pending("/x", False)
        scheduler.set_pending("/y", False)
        self.assertFalse(scheduler.PENDING.exists())

    def test_sigterm_mid_run_still_restores_work_mode(self):
        repo = work_mode_project()
        code = (
            "import os, signal, sys\n"
            f"sys.path.insert(0, {os.path.dirname(os.path.abspath(scheduler.__file__))!r})\n"
            "import scheduler\n"
            "signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))\n"
            "result = {}\n"
            f"scheduler.run_in_build_mode({repo!r}, lambda: os.kill(os.getpid(), signal.SIGTERM) or {{}}, result)\n"
        )
        import subprocess, sys as _sys
        p = subprocess.run([_sys.executable, "-c", code], env={**os.environ, "AIW_UPKEEP_HOME": tempfile.mkdtemp()})
        self.assertEqual(p.returncode, 143)
        self.assertEqual(read(repo, ".claude/calls"), ["build", "work"])
        self.assertEqual(read(repo, ".claude/mode"), ["work"])

    def test_a_switch_that_dirties_the_tree_means_no_run(self):
        repo = work_mode_project()
        open(os.path.join(repo, ".claude/dirty-build"), "w").close()
        ran = []
        out = scheduler.run_in_build_mode(repo, lambda: ran.append(1) or {}, {})
        self.assertEqual(ran, [])
        self.assertIn("changed the tree", out["mode_switch"])
        self.assertEqual(read(repo, ".claude/mode"), ["work"])

    def test_a_run_that_leaves_the_tree_changed_is_reported(self):
        repo = work_mode_project()
        def run():
            open(os.path.join(repo, "left-behind.txt"), "w").close()
            return {"outcome": "finished"}
        out = scheduler.run_in_build_mode(repo, run, {})
        self.assertIn("left-behind.txt", out["tree_changed"])

    def test_a_half_switched_project_is_still_flipped(self):
        repo = work_mode_project()
        os.rename(os.path.join(repo, ".claude/skills-off/aiw-upkeep"), os.path.join(repo, ".claude/skills/aiw-upkeep"))
        self.assertTrue(scheduler.in_work_mode(repo))

    def test_a_failed_switch_to_build_means_no_run(self):
        repo = work_mode_project()
        open(os.path.join(repo, ".claude/fail-build"), "w").close()
        ran = []
        out = scheduler.run_in_build_mode(repo, lambda: ran.append(1) or {}, {})
        self.assertEqual(ran, [])
        self.assertEqual(out["outcome"], "not run")
        self.assertIn("mode.sh build failed", out["mode_switch"])

    def test_a_failed_return_to_work_is_reported(self):
        repo = work_mode_project()
        open(os.path.join(repo, ".claude/fail-work"), "w").close()
        out = scheduler.run_in_build_mode(repo, lambda: {"outcome": "finished"}, {})
        self.assertIn("mode.sh work failed", out["mode_restore"])
        self.assertEqual(scheduler.pending(), [repo])
        scheduler.set_pending(repo, False)


def git(cwd, *args):
    subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", *args], cwd=cwd, check=True,
                   capture_output=True, text=True)


def head(repo, ref="HEAD"):
    return subprocess.run(["git", "rev-parse", ref], cwd=repo, capture_output=True, text=True).stdout.strip()


class Deploy(unittest.TestCase):
    """deploy against a real bare origin, a main checkout, and a second clone that merges."""

    def setUp(self):
        root = tempfile.mkdtemp()
        self.origin, self.repo, self.other = (os.path.join(root, n) for n in ("origin.git", "tool", "other"))
        subprocess.run(["git", "init", "-q", "--bare", "-b", "main", self.origin], check=True)
        git(root, "clone", "-q", self.origin, self.other)
        open(os.path.join(self.other, "app.txt"), "w").write("v1\n")
        git(self.other, "add", "-A")
        git(self.other, "commit", "-q", "-m", "v1")
        git(self.other, "push", "-q", "origin", "main")
        git(root, "clone", "-q", self.origin, self.repo)
        for f in ("deploy-projects", "deploy-state.json", "deploys.jsonl"):
            try:
                os.remove(os.path.join(STATE, f))
            except FileNotFoundError:
                pass
        with open(os.path.join(STATE, "deploy-projects"), "w") as fh:
            fh.write(f"# own tools only\n{self.repo}\n")

    def merge_upstream(self, text="v2\n"):
        open(os.path.join(self.other, "app.txt"), "w").write(text)
        git(self.other, "commit", "-q", "-am", text.strip())
        git(self.other, "push", "-q", "origin", "main")

    def hook(self, body):
        os.makedirs(os.path.join(self.repo, "scripts"), exist_ok=True)
        path = os.path.join(self.repo, "scripts", "deploy.sh")
        with open(path, "w") as fh:
            fh.write("#!/usr/bin/env bash\n" + body)
        os.chmod(path, 0o755)
        git(self.repo, "add", "-A")
        git(self.repo, "commit", "-q", "-m", "hook")
        git(self.repo, "push", "-q", "origin", "main")
        git(self.other, "pull", "-q")

    def state(self):
        return scheduler.deploy_state()[self.repo]

    def test_a_merge_upstream_reaches_the_main_checkout(self):
        self.merge_upstream()
        scheduler.cmd_deploy([])
        self.assertEqual(open(os.path.join(self.repo, "app.txt")).read(), "v2\n")
        self.assertEqual(self.state()["status"], "deployed")

    def test_a_project_not_listed_is_never_touched(self):
        open(os.path.join(STATE, "deploy-projects"), "w").write("# none\n")
        self.merge_upstream()
        before = head(self.repo)
        scheduler.cmd_deploy([])
        self.assertEqual(head(self.repo), before)

    def test_a_checkout_on_another_branch_is_left_and_reported(self):
        git(self.repo, "switch", "-q", "-c", "feature")
        self.merge_upstream()
        scheduler.cmd_deploy([])
        self.assertEqual(open(os.path.join(self.repo, "app.txt")).read(), "v1\n")
        self.assertEqual(self.state()["status"], "blocked")
        self.assertIn("on feature", self.state()["why"])

    def test_a_checkout_on_another_branch_with_nothing_missing_needs_nothing(self):
        git(self.repo, "switch", "-q", "-c", "feature")
        scheduler.cmd_deploy([])
        self.assertEqual(self.state()["status"], "current")

    def test_uncommitted_changes_are_never_overwritten(self):
        self.merge_upstream()
        open(os.path.join(self.repo, "app.txt"), "w").write("local edit\n")
        scheduler.cmd_deploy([])
        self.assertEqual(open(os.path.join(self.repo, "app.txt")).read(), "local edit\n")
        self.assertEqual(self.state()["status"], "blocked")

    def test_the_hook_gets_the_old_and_new_commit(self):
        self.hook('echo "$1 $2" > "$(dirname "$0")/../hook-args"\n')
        scheduler.cmd_deploy([])  # first sight: runs once with no previous commit
        first = head(self.repo)
        self.merge_upstream()
        scheduler.cmd_deploy([])
        args = open(os.path.join(self.repo, "hook-args")).read().split()
        self.assertEqual(args, [first, head(self.repo)])

    def test_a_failed_hook_is_reported_and_retried_until_it_succeeds(self):
        self.hook('[ -f "$(dirname "$0")/../ok" ] || { echo "install broke" >&2; exit 3; }\n')
        scheduler.cmd_deploy([])
        self.assertEqual(self.state()["status"], "failed")
        self.assertIn("exited 3: install broke", self.state()["why"])
        open(os.path.join(self.repo, "ok"), "w").close()
        scheduler.cmd_deploy([])
        self.assertEqual(self.state()["status"], "deployed")

    def test_the_report_names_work_that_is_not_live(self):
        git(self.repo, "switch", "-q", "-c", "feature")
        self.merge_upstream()
        scheduler.cmd_deploy([])
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            scheduler.print_deploy_needs()
        self.assertIn("tool: blocked", out.getvalue())
        self.assertIn("1 merged commit(s) not live", out.getvalue())

    def test_an_ignored_local_file_is_never_overwritten_by_a_merge(self):
        open(os.path.join(self.repo, ".git", "info", "exclude"), "a").write("secret.env\n")
        open(os.path.join(self.repo, "secret.env"), "w").write("LOCAL\n")
        open(os.path.join(self.other, "secret.env"), "w").write("UPSTREAM\n")
        git(self.other, "add", "secret.env")
        git(self.other, "commit", "-q", "-m", "track secret.env")
        git(self.other, "push", "-q", "origin", "main")
        scheduler.cmd_deploy([])
        self.assertEqual(open(os.path.join(self.repo, "secret.env")).read(), "LOCAL\n")
        self.assertEqual(self.state()["status"], "failed")

    def test_a_failed_hook_stays_reported_while_the_checkout_is_on_another_branch(self):
        self.hook("exit 3\n")
        scheduler.cmd_deploy([])
        git(self.repo, "switch", "-q", "-c", "feature")
        scheduler.cmd_deploy([])
        self.assertEqual(self.state()["status"], "failed")

    def test_a_new_merge_while_blocked_keeps_when_the_wait_began(self):
        git(self.repo, "switch", "-q", "-c", "feature")
        self.merge_upstream()
        scheduler.cmd_deploy([])
        began = self.state()["at"]
        os.environ["AIW_UPKEEP_NOW"] = str(int(time.time()) + 3600)
        try:
            self.merge_upstream("v3\n")
            scheduler.cmd_deploy([])
        finally:
            del os.environ["AIW_UPKEEP_NOW"]
        self.assertEqual(self.state()["at"], began)
        self.assertIn("2 merged commit(s)", self.state()["why"])

    def test_nothing_is_touched_while_a_nightly_run_holds_the_lock(self):
        self.merge_upstream()
        before = head(self.repo)
        with open(os.path.join(STATE, "run.lock"), "w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            scheduler.cmd_deploy([])
        self.assertEqual(head(self.repo), before)


AIW = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORKFLOW = "ai-workflow.md"


def version(repo):
    for line in open(os.path.join(repo, WORKFLOW)):
        if line.startswith("Version:"):
            return line.split()[1]


class AiwSync(unittest.TestCase):
    """aiw updates against a clone of this repository as the source and real installs as targets."""

    def setUp(self):
        root = os.path.realpath(tempfile.mkdtemp())
        self.source, self.target = os.path.join(root, "aiw"), os.path.join(root, "app")
        git(root, "clone", "-q", "--bare", AIW, os.path.join(root, "aiw.git"))
        git(root, "clone", "-q", os.path.join(root, "aiw.git"), self.source)
        os.makedirs(self.target)
        git(self.target, "init", "-q", "-b", "main")
        open(os.path.join(self.target, "README"), "w").write("app\n")
        subprocess.run([os.path.join(self.source, "scripts", "install.sh"), "--source", self.source,
                        "--target", self.target, "--tool", "claude"], check=True, capture_output=True)
        git(self.target, "add", "-A")
        git(self.target, "commit", "--no-verify", "-q", "-m", "app")
        self.projects = os.path.join(root, "projects")
        self.session(self.target)
        for f in ("deploy-projects", "deploy-state.json", "deploys.jsonl", "aiw-sync-state.json"):
            try:
                os.remove(os.path.join(STATE, f))
            except FileNotFoundError:
                pass
        with open(os.path.join(STATE, "deploy-projects"), "w") as fh:
            fh.write(f"{self.source}\n")
        self.old_projects, scheduler.PROJECTS = scheduler.PROJECTS, scheduler.Path(self.projects)

    def tearDown(self):
        scheduler.PROJECTS = self.old_projects

    def session(self, cwd, name="s.jsonl", age=2 * 3600):
        d = os.path.join(self.projects, cwd.replace("/", "-"))
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, name)
        with open(path, "w") as fh:
            fh.write(json.dumps({"cwd": cwd, "entrypoint": "cli"}) + "\n")
        t = time.time() - age
        os.utime(path, (t, t))

    def release(self, new="99.0.0", push=True):
        path = os.path.join(self.source, WORKFLOW)
        old = version(self.source)
        with open(path) as fh:
            text = fh.read()
        with open(path, "w") as fh:
            fh.write(text.replace(f"Version: {old}", f"Version: {new}", 1))
        git(self.source, "commit", "--no-verify", "-q", "-am", f"release {new}")
        if push:
            git(self.source, "push", "-q", "--no-verify", "origin", "HEAD")

    def entry(self):
        return scheduler.aiw_sync_state()["targets"][self.target]

    def test_a_release_reaches_a_project_whose_copy_is_gitignored(self):
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(version(self.target), "99.0.0")
        self.assertEqual(self.entry()["status"], "updated")

    def test_a_project_with_its_copy_committed_is_never_touched(self):
        git(self.target, "add", "-f", WORKFLOW)
        git(self.target, "commit", "--no-verify", "-q", "-m", "commit the copy")
        before = version(self.target)
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(version(self.target), before)
        self.assertNotIn(self.target, scheduler.aiw_sync_state()["targets"])

    def test_a_project_already_current_is_not_rerun(self):
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "current")
        self.assertFalse(os.path.exists(os.path.join(STATE, "deploys.jsonl")))

    def test_nothing_updates_while_the_aiw_checkout_is_off_its_default_branch(self):
        git(self.source, "switch", "-q", "-c", "feature")
        self.release()
        before = version(self.target)
        scheduler.sync_aiw()
        self.assertEqual(version(self.target), before)

    def test_an_update_that_changes_a_committed_worktree_list_is_reported(self):
        own = os.path.join(self.target, ".worktreeinclude")
        with open(own, "w") as fh:
            fh.write(".env\n")
        git(self.target, "add", "-f", ".worktreeinclude")
        git(self.target, "commit", "--no-verify", "-q", "-m", "own list")
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed")
        self.assertIn(".worktreeinclude", self.entry()["why"])

    def test_an_update_that_changes_a_committed_file_is_reported(self):
        gi = os.path.join(self.target, ".gitignore")
        with open(gi) as fh:
            text = fh.read()
        with open(gi, "w") as fh:
            fh.write(text.replace(".claude/\n", ""))
        git(self.target, "commit", "--no-verify", "-q", "-am", "drop a line from the block")
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed")
        self.assertIn(".gitignore", self.entry()["why"])
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed", "stays until the change is committed")
        git(self.target, "commit", "--no-verify", "-q", "-am", "take the block")
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "current")

    def test_a_failed_update_is_reported_and_retried(self):
        self.release()
        target_md = os.path.join(self.target, WORKFLOW)
        os.chmod(target_md, 0o444)
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "failed")
        os.chmod(target_md, 0o644)
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "updated")
        self.assertEqual(version(self.target), "99.0.0")

    def test_a_project_found_in_a_later_session_is_picked_up(self):
        other = os.path.join(os.path.dirname(self.target), "later")
        shutil.copytree(self.target, other)
        scheduler.sync_aiw()
        self.session(other, "t.jsonl", age=3600)
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(version(other), "99.0.0")

    def test_an_unpushed_commit_on_the_aiw_checkout_is_never_shipped(self):
        before = version(self.target)
        self.release(push=False)
        scheduler.sync_aiw()
        self.assertEqual(version(self.target), before)

    def test_uncommitted_edits_to_a_committed_aiw_file_hold_the_update(self):
        hook = os.path.join(self.target, ".githooks", "pre-push")
        git(self.target, "add", "-f", hook)
        git(self.target, "commit", "--no-verify", "-q", "-m", "track a hook")
        with open(hook, "a") as fh:
            fh.write("# my edit\n")
        self.release()
        scheduler.sync_aiw()
        self.assertIn("# my edit", open(hook).read())
        self.assertEqual(self.entry()["status"], "blocked")
        self.assertIn(".githooks/pre-push", self.entry()["why"])

    def test_a_project_in_use_is_left_until_its_session_goes_quiet(self):
        self.session(self.target, "live.jsonl", age=60)
        self.release()
        before = version(self.target)
        scheduler.sync_aiw()
        self.assertEqual(version(self.target), before)

    def test_a_changed_warning_survives_a_pass_where_the_project_looked_ineligible(self):
        gi = os.path.join(self.target, ".gitignore")
        with open(gi) as fh:
            text = fh.read()
        with open(gi, "w") as fh:
            fh.write(text.replace(".claude/\n", ""))
        git(self.target, "commit", "--no-verify", "-q", "-am", "drop a line from the block")
        self.release()
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed")
        os.rename(gi, gi + ".aside")
        scheduler.sync_aiw()
        os.rename(gi + ".aside", gi)
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed")
        git(self.target, "add", ".gitignore")
        scheduler.sync_aiw()
        self.assertEqual(self.entry()["status"], "changed", "staged is not committed")

    def test_an_interrupted_update_is_run_again(self):
        self.release()
        scheduler.sync_aiw()
        dropped = os.path.join(self.target, ".claude", "skills", "aiw-upkeep", "SKILL.md")
        os.remove(dropped)
        state = scheduler.aiw_sync_state()
        state["targets"][self.target]["status"] = "updating"
        scheduler.write_json(scheduler.AIW_SYNC_STATE, state)
        scheduler.sync_aiw()
        self.assertTrue(os.path.exists(dropped))
        self.assertEqual(self.entry()["status"], "updated")

    def test_the_report_names_an_update_needing_a_look(self):
        self.release()
        os.chmod(os.path.join(self.target, WORKFLOW), 0o444)
        scheduler.sync_aiw()
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            scheduler.print_deploy_needs()
        self.assertIn("aiw updates needing a look", out.getvalue())
        self.assertIn("app: failed", out.getvalue())


if __name__ == "__main__":
    unittest.main()
