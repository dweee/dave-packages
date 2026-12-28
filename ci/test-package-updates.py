#!/usr/bin/env python3
import base64
import copy
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("package_updates", SOURCE / "ci/package-updates.py")
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)
PIN = "pkgs/codexbar/cli-pin.json"


def pins(version):
    return (json.dumps({"version": version, "revision": "a" * 40, "hash": "sha256-" + "A" * 43 + "=",
                        "swiftpmDepsHash": "sha256-" + "B" * 43 + "="}, indent=2) + "\n").encode()


class Publication(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        directory = Path(self.temporary.name)
        self.root, self.remote = directory / "checkout", directory / "remote.git"
        self.root.mkdir()
        self.env_patch = patch.dict(os.environ, {"GIT_CONFIG_GLOBAL": "/dev/null", "GIT_CONFIG_NOSYSTEM": "1",
                                                "AUTOMATION_TOKEN": "fixture-not-a-secret"})
        self.env_patch.start()
        self.addCleanup(self.env_patch.stop)
        self.g("init", "-q", "--initial-branch=main")
        self.g("config", "user.name", "Package updater")
        self.g("config", "user.email", "package-updater@monke.fail")
        (self.root / PIN).parent.mkdir(parents=True)
        (self.root / PIN).write_bytes(pins("1.0.0"))
        self.g("add", ".")
        self.g("commit", "-qm", "fixture base")
        subprocess.run(["git", "init", "-q", "--bare", str(self.remote)], check=True)
        self.g("remote", "add", "origin", str(self.remote))
        self.g("push", "-q", "origin", "HEAD:refs/heads/main")
        self.base = self.g("rev-parse", "HEAD")
        self.rules = {"repository": "fixture/catalog", "branch": "main", "remote": str(self.remote), "forge": "github"}
        self.calls, self.pr = [], None
        for obj, field, value in [(u, "ROOT", self.root), (u.channel, "ROOT", self.root)]:
            p = patch.object(obj, field, value)
            p.start()
            self.addCleanup(p.stop)
        self.config_patch = patch.object(u, "configuration", return_value=({}, self.rules, {PIN}))
        self.config_mock = self.config_patch.start()
        self.addCleanup(self.config_patch.stop)
        api_patch = patch.object(u.forge, "api", side_effect=self.api)
        self.dispatch_patch = patch.object(u.forge, "dispatch_input_checks", return_value=None)
        for p in (api_patch, self.dispatch_patch):
            p.start()
            self.addCleanup(p.stop)

    def g(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.root, text=True, stderr=subprocess.DEVNULL).strip()

    def remote_tip(self):
        value = self.g("ls-remote", "--heads", str(self.remote), "refs/heads/" + u.BRANCH)
        return value.split()[0] if value else None

    def proposal(self, version="3.0.0"):
        old, new = (self.root / PIN).read_bytes(), pins(version)
        value = {"version": 1, "repository": self.rules["repository"], "base": self.base,
                 "reports": {"codexbar-cli": {"newVersion": version}},
                 "files": {PIN: {"oldSHA256": u.digest(old), "newSHA256": u.digest(new),
                                  "content": base64.b64encode(new).decode()}}}
        path = Path(self.temporary.name) / "proposal.json"
        path.write_text(json.dumps(value))
        return path

    def old_branch(self):
        (self.root / PIN).write_bytes(pins("2.0.0"))
        self.g("add", PIN)
        tree = self.g("write-tree")
        head = self.g("commit-tree", tree, "-p", self.base, "-m", "old automated pins")
        self.g("push", "-q", "origin", head + ":refs/heads/" + u.BRANCH)
        self.g("restore", "--source=HEAD", "--staged", "--worktree", PIN)
        self.pr = {"number": 7, "body": u.MARKER, "state": "open", "base": {"ref": "main"},
                   "head": {"ref": u.BRANCH, "sha": head, "repo": {"full_name": self.rules["repository"]}},
                   "html_url": "https://example.invalid/pull/7"}
        return head

    def api(self, rules, method, endpoint, data=None):
        self.calls.append((method, endpoint, data))
        if method == "GET" and "/branches/" in endpoint:
            return {"commit": {"sha": self.base}}
        if method == "GET" and "/pulls?" in endpoint:
            return [copy.deepcopy(self.pr)] if self.pr else []
        if method == "GET" and "/check-runs?" in endpoint:
            return {"check_runs": []}
        if method == "GET" and "/statuses?" in endpoint:
            return []
        if method == "GET" and endpoint.endswith("/pulls/7"):
            result = copy.deepcopy(self.pr)
            result["head"]["sha"] = self.remote_tip()
            return result
        if method == "POST" and endpoint.endswith("/pulls"):
            return {"number": 7, "html_url": "https://example.invalid/pull/7"}
        if method in {"POST", "PATCH"}:
            return {}
        raise AssertionError((method, endpoint))

    def test_pr_can_temporarily_report_the_previous_head_after_push(self):
        self.old_branch()
        stale = [copy.deepcopy(self.pr)]
        def delayed(*args):
            if args[1] == "GET" and args[2].endswith("/pulls/7") and stale:
                return stale.pop()
            return self.api(*args)
        with patch.object(u.forge, "api", side_effect=delayed), patch.object(u, "time") as clock:
            self.assertEqual(u.publish(self.proposal()), self.remote_tip())
        clock.sleep.assert_called_once_with(1)
        self.assertEqual(sum(method == "PATCH" for method, _, _ in self.calls), 1)

    def test_unexpected_pr_head_stops_without_retry_or_comment(self):
        self.old_branch()
        def changed(*args):
            result = self.api(*args)
            if args[1] == "GET" and args[2].endswith("/pulls/7"):
                result["head"]["sha"] = "f" * 40
            return result
        with patch.object(u.forge, "api", side_effect=changed), patch.object(u, "time") as clock:
            with self.assertRaisesRegex(ValueError, "changed after branch publication"):
                u.publish(self.proposal())
        clock.sleep.assert_not_called()
        self.assertFalse(any(method != "GET" for method, _, _ in self.calls))

    def test_first_publication_creates_one_fixed_branch_and_pr(self):
        head = u.publish(self.proposal())
        self.assertEqual(head, self.remote_tip())
        self.assertEqual(self.g("show", head + ":" + PIN), pins("3.0.0").decode().strip())
        created = [c for c in self.calls if c[0] == "POST" and c[1].endswith("/pulls")]
        self.assertEqual(len(created), 1)
        self.assertEqual(created[0][2]["head"], u.BRANCH)

    def test_reuse_keeps_old_head_and_new_canonical_base_without_force(self):
        old = self.old_branch()
        (self.root / "README.md").write_text("canonical source improvement\n")
        self.g("add", "README.md")
        self.g("commit", "-qm", "advance canonical source")
        self.g("push", "-q", "origin", "HEAD:refs/heads/main")
        self.base = self.g("rev-parse", "HEAD")
        head = u.publish(self.proposal())
        for ancestor in [old, self.base]:
            self.g("merge-base", "--is-ancestor", ancestor, head)
        self.assertEqual(self.g("show", head + ":README.md"), "canonical source improvement")
        self.assertFalse(any(c[0] == "POST" and c[1].endswith("/pulls") for c in self.calls))
        self.assertTrue(any(c[1].endswith("/comments") for c in self.calls))

    def test_manual_source_commit_is_preserved(self):
        old = self.old_branch()
        self.g("switch", "--detach", "-q", old)
        (self.root / "source.py").write_text("manual source fix\n")
        self.g("add", "source.py")
        self.g("commit", "-qm", "manual source fix")
        manual = self.g("rev-parse", "HEAD")
        self.g("push", "-q", "origin", "HEAD:refs/heads/" + u.BRANCH)
        self.g("switch", "-q", "main")
        self.pr["head"]["sha"] = manual
        with self.assertRaisesRegex(ValueError, "manual source"):
            u.publish(self.proposal())
        self.assertEqual(self.remote_tip(), manual)

    def test_manual_pin_commit_is_preserved_too(self):
        old = self.old_branch()
        self.g("switch", "--detach", "-q", old)
        (self.root / PIN).write_bytes(pins("2.1.0"))
        self.g("add", PIN)
        self.g("-c", "user.name=Human", "-c", "user.email=human@example.invalid", "commit", "-qm", "manual pin adjustment")
        manual = self.g("rev-parse", "HEAD")
        self.g("push", "-q", "origin", "HEAD:refs/heads/" + u.BRANCH)
        self.g("switch", "-q", "main")
        self.pr["head"]["sha"] = manual
        with self.assertRaisesRegex(ValueError, "manual source"):
            u.publish(self.proposal())
        self.assertEqual(self.remote_tip(), manual)

    def test_active_checks_do_not_interrupt_current_candidate(self):
        old = self.old_branch()
        with patch.object(u, "checks_running", return_value=True):
            self.assertEqual(u.publish(self.proposal()), old)
        self.assertEqual(self.remote_tip(), old)
        self.assertEqual(self.g("status", "--porcelain"), "")

    def test_concurrent_branch_advance_rejects_publication(self):
        old = self.old_branch()
        with patch.object(u, "remote_head", side_effect=[old, "e" * 40]), self.assertRaisesRegex(ValueError, "advanced"):
            u.publish(self.proposal())
        self.assertEqual(self.remote_tip(), old)

    def test_legacy_guard_runs_before_any_routine_branch_is_created(self):
        with patch.object(u, "protect_legacy_package_prs", side_effect=ValueError("legacy preservation")), \
                self.assertRaisesRegex(ValueError, "legacy preservation"):
            u.publish(self.proposal())
        self.assertIsNone(self.remote_tip())
        self.assertFalse(any(method != "GET" for method, _, _ in self.calls))
        self.assertEqual(self.g("status", "--porcelain"), "")

    def test_bad_hash_and_undeclared_paths_never_publish(self):
        for change in ["hash", "path"]:
            path = self.proposal()
            value = json.loads(path.read_text())
            if change == "hash":
                value["files"][PIN]["newSHA256"] = "0" * 64
            else:
                value["files"]["../escape"] = value["files"].pop(PIN)
            path.write_text(json.dumps(value))
            with self.subTest(change=change), self.assertRaises(ValueError):
                u.publish(path)
            self.assertIsNone(self.remote_tip())

    def test_no_update_is_a_true_noop(self):
        path = self.proposal()
        value = json.loads(path.read_text())
        value["files"] = {}
        path.write_text(json.dumps(value))
        self.assertIsNone(u.publish(path))
        self.assertEqual(self.calls, [])
        self.assertEqual(self.g("status", "--porcelain"), "")

    def test_prepare_generates_data_only_and_reuses_frozen_targets(self):
        script = self.root / "pkgs/codexbar/update.py"
        script.write_text('''import argparse,json,pathlib
p=argparse.ArgumentParser();p.add_argument('--write-snapshot');p.add_argument('--snapshot');p.add_argument('--apply',action='store_true');a=p.parse_args()
f=pathlib.Path('pkgs/codexbar/cli-pin.json');old=json.loads(f.read_text());new=dict(old,version='2.0.0')
if a.write_snapshot:pathlib.Path(a.write_snapshot).write_text('{"target":"2.0.0"}')
if a.apply:f.write_text(json.dumps(new)+'\\n')
print(json.dumps({'changed':old!=new}))
''')
        self.g("add", "pkgs/codexbar/update.py")
        self.g("commit", "-qm", "fixture canonical handler")
        self.base = self.g("rev-parse", "HEAD")
        policy = {"handlers": {"codexbar-cli": {"script": "pkgs/codexbar/update.py", "files": [PIN]},
                               "unused": {"script": "pkgs/unused/update.py", "files": ["pkgs/unused/pin.json"]}}}
        self.config_mock.return_value = policy, self.rules, {PIN}
        proposal = Path(self.temporary.name) / "prepared.json"
        value = u.prepare(proposal, handler="codexbar-cli")
        self.assertEqual(value["base"], self.base)
        self.assertEqual(set(value["files"]), {PIN})
        self.assertEqual(json.loads(base64.b64decode(value["files"][PIN]["content"]))["version"], "2.0.0")
        self.g("add", PIN)
        self.g("commit", "-qm", "fixture accept generated pins")
        frozen = Path(self.temporary.name) / "snapshots"
        frozen.mkdir()
        (frozen / "codexbar-cli.json").write_text('{"target":"2.0.0"}')
        again = u.prepare(proposal, frozen, handler="codexbar-cli")
        self.assertEqual(again["files"], {})
        self.assertEqual(self.g("status", "--porcelain"), "")

    def test_a_failing_handler_is_left_out_without_blocking_the_others(self):
        other = "pkgs/blackglass/pin.json"
        good = self.root / "pkgs/codexbar/update.py"
        good.write_text("""import argparse,pathlib,json
p=argparse.ArgumentParser();p.add_argument('--write-snapshot');p.add_argument('--snapshot');p.add_argument('--apply',action='store_true');a=p.parse_args()
f=pathlib.Path('pkgs/codexbar/cli-pin.json')
if a.write_snapshot:pathlib.Path(a.write_snapshot).write_text('{}')
if a.apply:f.write_text(json.dumps(dict(json.loads(f.read_text()),version='2.0.0'))+'\\n');print('{}')
""")
        bad = self.root / "pkgs/blackglass/update.py"
        bad.parent.mkdir(parents=True)
        bad.write_text("""import pathlib,sys
if '--apply' in sys.argv:
    pathlib.Path('pkgs/blackglass/pin.json').write_text('half written')
    pathlib.Path('stray').write_text('x')
    sys.exit(1)
if '--write-snapshot' in sys.argv:pathlib.Path(sys.argv[-1]).write_text('{}')
""")
        (self.root / other).write_text("{}\n")
        self.g("add", ".")
        self.g("commit", "-qm", "fixture handlers")
        policy = {"handlers": {"broken": {"script": "pkgs/blackglass/update.py", "files": [other]},
                               "codexbar-cli": {"script": "pkgs/codexbar/update.py", "files": [PIN]}}}
        self.config_mock.return_value = policy, self.rules, {PIN, other}
        value = u.prepare(Path(self.temporary.name) / "prepared.json")
        self.assertEqual(set(value["files"]), {PIN})
        self.assertEqual(set(value["failed"]), {"broken"})
        self.assertEqual((self.root / other).read_text(), "{}\n")
        self.assertFalse((self.root / "stray").exists())
        self.assertIn('"broken"', u.report_block(value["failed"], {}))

    def test_lookups_never_run_with_the_publication_token(self):
        workflow = (SOURCE / ".github/workflows/package-updates.yml").read_text()
        publish = workflow[workflow.index("\n  publish:\n"):workflow.index("\n  report-failures:\n")]
        self.assertNotIn("GH_TOKEN: ${{ github.token }}\n          # Read-only", publish)
        self.assertNotIn("package-updates.py verify", publish)
        self.assertIn("needs: [prepare, verify]", publish)
        verify = workflow[workflow.index("\n  verify:\n"):workflow.index("\n  publish:\n")]
        self.assertNotIn("write", verify.split("steps:")[0])
        proposal = self.proposal()
        with patch.object(u.generic, "api", side_effect=AssertionError("publication looked up upstream")), \
                self.assertRaises(ValueError):
            u.publish(proposal, "0" * 64)

    def test_the_pull_request_gate_selects_and_reports_every_handler(self):
        policy, _, _ = self.registry()
        self.assertEqual(u.pins_to_check(policy, {"pkgs/infrared/default.nix"}), ["infrared"])
        self.assertEqual(u.pins_to_check(policy, {"pkgs/horizon/sources.json"}), ["horizon"])
        self.assertEqual(u.pins_to_check(policy, {"README.md", "pkgs/yaas/default.nix"}), [])
        self.assertLessEqual({"geoip", "horizon", "lightning"},
                             set(u.pins_to_check(policy, {"ci/package-updates.py"})))
        ran = []

        def failing(name):
            ran.append(name)
            if name == "horizon":
                raise ValueError("broken")

        with patch.object(u, "configuration", return_value=(policy, None, set())), \
                patch.object(u, "gate", side_effect=failing), self.assertRaises(ValueError):
            u.check_pins(["horizon", "lightning"])
        self.assertEqual(ran, ["horizon", "lightning"])

    def registry(self):
        """The real handler registry, read from the source checkout."""
        self.config_patch.stop()
        try:
            with patch.object(u, "ROOT", SOURCE):
                return u.configuration()
        finally:
            self.config_patch.start()

    def test_the_gate_job_is_read_only(self):
        workflow = (SOURCE / ".github/workflows/package-updates.yml").read_text()
        job = workflow[workflow.index("\n  package-gate:\n"):workflow.index("\n  prepare:\n")]
        self.assertIn("    permissions:\n      contents: read\n    env:", job)
        self.assertIn("persist-credentials: false", job)
        self.assertNotIn("secrets.", job)
        self.assertIn("github.event_name == 'pull_request'", job)

    def test_each_required_check_name_belongs_to_one_pull_request_workflow(self):
        owners = {"test": [], "package-gate": []}
        for path in sorted((SOURCE / ".github/workflows").glob("*.yml")):
            text = path.read_text()
            if not re.search(r"(?m)^  pull_request:", text):
                continue
            for name in owners:
                if re.search(rf"(?m)^  {name}:$|^    name: ['\"]?{name}['\"]?$", text):
                    owners[name].append(path.name)
        self.assertEqual(owners, {"test": ["pr-checks.yml"], "package-gate": ["package-updates.yml"]})

    def test_only_the_publish_jobs_can_read_the_updater_app_key(self):
        workflows = SOURCE / ".github/workflows"
        users = {path.name: path.read_text() for path in sorted(workflows.glob("*.yml"))
                 if "UPDATER_APP" in path.read_text() or "environment: updater" in path.read_text()}
        self.assertEqual(sorted(users), ["package-updates.yml", "scheduled-updates.yml"])
        for name, workflow in users.items():
            self.assertEqual(workflow.count("secrets.UPDATER_APP_PRIVATE_KEY"), 1, name)
            self.assertEqual(workflow.count("environment: updater"), 1, name)
        workflow = users["package-updates.yml"]
        publish = workflow[workflow.index("\n  publish:\n"):workflow.index("\n  report-failures:\n")]
        self.assertIn("secrets.UPDATER_APP_PRIVATE_KEY", publish)
        self.assertIn("environment: updater", publish)
        self.assertIn("    permissions:\n      contents: read\n      actions: write\n    env:", publish)
        self.assertNotIn("nix-action", publish)

    def test_package_gate_is_a_unique_name_that_every_pull_request_reports(self):
        workflows = SOURCE / ".github/workflows"
        owners = [path.name for path in sorted(workflows.glob("*.yml"))
                  if re.search(r"(?m)^  package-gate:$|^ +name: package-gate$", path.read_text())]
        self.assertEqual(owners, ["package-updates.yml"])
        workflow = (workflows / "package-updates.yml").read_text()
        self.assertIn("\n    name: package-gate\n", workflow)
        # No path or branch filter: an unrelated PR must get a result, not wait.
        self.assertIn("\n  pull_request:\npermissions:", workflow)
        job = workflow[workflow.index("\n  package-gate:\n"):workflow.index("\n  prepare:\n")]
        self.assertIn("if: ${{ github.event_name == 'pull_request' || ", job)
        self.assertNotIn("needs:", job)

    def test_input_update_gets_the_gate_status_only_from_a_job_that_ran(self):
        rules = {"forge": "github", "repository": "o/r", "branch": "main",
                 "requiredStatusChecks": [{"context": "package-gate", "workflow": "package-updates.yml"}]}
        head = "a" * 40
        live = {"state": "open", "body": u.forge.INPUT_MARKER, "base": {"ref": "main"},
                "head": {"ref": u.forge.INPUT_BRANCH, "sha": head, "repo": {"full_name": "o/r"}}}
        for gate_conclusion, expected in [("success", ["success", "success"]), ("skipped", ["success", "failure"]),
                                          ("failure", ["success", "failure"]), (None, ["success", "failure"])]:
            posted = []

            def api(rules_, method, endpoint, data=None, token=None):
                if method == "POST":
                    posted.append((data["context"], data["state"]))
                    return {}
                if "/workflows/" in endpoint:
                    cancelled = {"id": 1, "conclusion": "cancelled"}
                    done = {"id": 2 if "pr-checks" in endpoint else 3, "conclusion": "success"}
                    return {"workflow_runs": [dict(run, head_sha=head, head_branch=u.forge.INPUT_BRANCH,
                                                   event="workflow_dispatch", status="completed", run_attempt=1)
                                              for run in (cancelled, done)]}
                if "/jobs" in endpoint:
                    jobs = [{"name": "test", "head_sha": head, "conclusion": "success"}]
                    if "/runs/3/" in endpoint:
                        jobs = [] if gate_conclusion is None else [
                            {"name": "package-gate", "head_sha": head, "conclusion": gate_conclusion}]
                    return {"jobs": jobs}
                if "/actions/runs/" in endpoint:
                    return {"status": "completed", "run_attempt": 1}
                return live

            with self.subTest(gate_conclusion), patch.object(u.forge, "api", side_effect=api), \
                    patch.dict(os.environ, {"AUTOMATION_STATUS_TOKEN": "fixture"}):
                try:
                    u.forge.publish_input_status(rules, "/repos/o/r", 1, head, timeout=0)
                except ValueError:
                    pass
                self.assertEqual(posted, list(zip(["test", "package-gate"], expected)))

    def test_a_run_that_never_ran_does_not_suppress_the_dispatch(self):
        for conclusion, dispatched in [("cancelled", True), ("startup_failure", True), ("skipped", True),
                                       ("failure", False), ("success", False), (None, False)]:
            posted = []

            def api(rules, method, endpoint, data=None):
                if method == "POST":
                    posted.append(endpoint)
                    return {}
                return {"workflow_runs": [{"id": 1, "conclusion": conclusion}]}

            self.dispatch_patch.stop()
            try:
                with self.subTest(conclusion), patch.object(u.forge, "api", side_effect=api):
                    u.forge.dispatch_input_checks({"forge": "github", "inputCheckWorkflows": []},
                                                  "/repos/o/r", {"head": {"ref": "b", "sha": "a" * 40}})
                    self.assertEqual(bool(posted), dispatched)
            finally:
                self.dispatch_patch.start()

    def test_an_unapproved_pull_request_run_does_not_suppress_the_dispatch(self):
        posted = []

        def api(rules, method, endpoint, data=None):
            if method == "POST":
                posted.append(endpoint)
                return {}
            # Only the bot's unapproved pull_request run exists for this commit.
            return {"workflow_runs": [] if "event=workflow_dispatch" in endpoint else [{"id": 1}]}

        self.dispatch_patch.stop()
        try:
            with patch.object(u.forge, "api", side_effect=api):
                u.forge.dispatch_input_checks({"forge": "github", "inputCheckWorkflows": ["package-updates.yml"]},
                                              "/repos/o/r", {"head": {"ref": "b", "sha": "a" * 40}})
        finally:
            self.dispatch_patch.start()
        self.assertTrue(any("package-updates.yml" in endpoint for endpoint in posted), posted)

    def test_failure_text_cannot_become_markdown(self):
        hostile = "[click](https://evil.invalid) @someone\n```\n# title ![x](https://evil.invalid/p)"
        text = u.report_block({"demo": hostile, "linked": "[click](https://evil.invalid/plain)"},
                              {"other": {"newVersion": "```\n[v](https://evil.invalid)"}})
        lines = text.split("\n")
        fences = [index for index, line in enumerate(lines) if line.lstrip().startswith("```")]
        self.assertEqual(len(fences), 2, text)
        outside = lines[:fences[0]] + lines[fences[1] + 1:]
        self.assertNotIn("evil.invalid", "\n".join(outside))

    def test_generic_pin_normalizer_allows_pins_only(self):
        entry = {"hashes": "github"}
        with patch.dict(u.GENERIC, {"pkgs/x.nix": entry}):
            before = b'version = "1.0";\ninstallPhase = "cp";\n'
            u.validate_change("pkgs/x.nix", before, before.replace(b"1.0", b"1.1"))
            with self.assertRaises(ValueError):
                u.validate_change("pkgs/x.nix", before, before.replace(b'"cp"', b'"rm"'))

    def test_every_registered_handler_name_is_a_valid_phase(self):
        # A name the shared logger refuses would abort the whole run, not one handler.
        policy = json.loads((Path(__file__).resolve().parent / "package-updates.json").read_text())
        names = [name for section in policy.values() if isinstance(section, dict) for name in section]
        self.assertIn("icloud3", names)
        for name in names:
            with self.subTest(name=name):
                u.forge.phase("discover-" + name)

    def test_a_failing_gate_drops_only_its_handler(self):
        geoip, other = "pkgs/byparr/geoip.json", PIN
        for name, target in [("geoip", geoip), ("codexbar", other)]:
            script = self.root / f"pkgs/{name}/update.py"
            script.parent.mkdir(parents=True, exist_ok=True)
            script.write_text("import pathlib,sys\n"
                              f"f=pathlib.Path({target!r})\n"
                              "if '--write-snapshot' in sys.argv: pathlib.Path(sys.argv[-1]).write_text('{}')\n"
                              "if '--apply' in sys.argv:\n    f.write_text(f.read_text().replace('1.0.0', '2.0.0'))\n    print('{}')\n")
        (self.root / geoip).parent.mkdir(parents=True, exist_ok=True)
        (self.root / geoip).write_text('"1.0.0"\n')
        self.g("add", ".")
        self.g("commit", "-qm", "fixture gated handlers")
        policy = {"handlers": {"codexbar-cli": {"script": "pkgs/codexbar/update.py", "files": [PIN]},
                               "geoip": {"script": "pkgs/geoip/update.py", "files": [geoip]}}}
        self.config_mock.return_value = policy, self.rules, {PIN, geoip}
        missing_asset = [["false"]]
        with patch.object(u, "gate_commands", side_effect=lambda name: missing_asset if name == "geoip" else []), \
                patch.object(u, "validate_change"):
            value = u.prepare(Path(self.temporary.name) / "prepared.json")
        self.assertEqual(set(value["files"]), {PIN})
        self.assertEqual(set(value["failed"]), {"geoip"})
        self.assertEqual((self.root / geoip).read_text(), '"1.0.0"\n')

    def test_publisher_checks_generic_pins_against_upstream(self):
        entry = {"file": "pkgs/demo/default.nix", "repo": "o/demo", "track": "release", "prefix": "v",
                 "hashes": "github"}
        old = ('{\n  version = "2.0.0";\n  src = { tag = "v2.0.0";\n    rev = "' + "a" * 40 + '";\n'
               '    hash = "sha256-' + "A" * 43 + '="; };\n}\n')
        new = old.replace("2.0.0", "2.1.0").replace("A" * 43, "B" * 43)
        path = self.root / entry["file"]
        path.parent.mkdir(parents=True)
        path.write_text(old)
        self.g("add", ".")
        self.g("commit", "-qm", "fixture generic pin")
        self.g("push", "-q", "origin", "HEAD:refs/heads/main")
        self.base = self.g("rev-parse", "HEAD")
        self.config_mock.return_value = {}, self.rules, {PIN, entry["file"]}
        upstream = patch.object(u.generic, "api", return_value={"tag_name": "v2.1.0"})
        cases = {"downgrade": new.replace("2.1.0", "1.9.0"),
                 "unrelated revision": new.replace("a" * 40, "c" * 40),
                 "upstream moved": new.replace("2.1.0", "2.0.5")}
        for label, content in {**cases, "agrees": new}.items():
            with self.subTest(label), patch.dict(u.GENERIC, {entry["file"]: entry}), \
                    patch.dict(u.GENERIC_NAMES, {entry["file"]: "demo"}), upstream:
                proposal = self.proposal()
                value = json.loads(proposal.read_text())
                value["files"][entry["file"]] = {
                    "oldSHA256": u.digest(old.encode()), "newSHA256": u.digest(content.encode()),
                    "content": base64.b64encode(content.encode()).decode()}
                value["reports"]["demo"] = {"newVersion": "x"}
                proposal.write_text(json.dumps(value))
                self.pr = None
                checked = Path(self.temporary.name) / "verified.json"
                u.verify(proposal, checked)
                head = u.publish(checked, u.digest(checked.read_bytes()))
                published = self.g("show", head + ":" + entry["file"])
                self.assertEqual(published, (new if label == "agrees" else old).strip())
                # The other package is published either way.
                self.assertEqual(self.g("show", head + ":" + PIN), pins("3.0.0").decode().strip())
                body = [data for method, endpoint, data in self.calls if method == "POST" and endpoint.endswith("/pulls")][-1]["body"]
                self.assertEqual('"demo": "' in body, label != "agrees")
                self.g("reset", "-q", "--hard", self.base)
                self.g("push", "-q", "origin", ":refs/heads/" + u.BRANCH)


class GuardTests(unittest.TestCase):
    def test_actual_handler_registry_has_disjoint_scoped_files(self):
        policy, rules, files = u.configuration()
        self.assertEqual(rules["repository"], "dweee/dave-packages")
        self.assertEqual(len(files), sum(len(p["files"]) for p in policy["handlers"].values()))

    def test_lightning_manifest_rejects_code_and_floating_revisions(self):
        path = "pkgs/lightning/pin.json"
        pin = {"version": "0.10.5", "revision": "b" * 40, "hash": "sha256-" + "A" * 43 + "="}
        valid = u.normalized(path, json.dumps(pin).encode())
        self.assertEqual(valid, u.normalized(path, json.dumps(pin | {"version": "0.10.6", "revision": "c" * 40}).encode()))
        for edit in [{"revision": "main"}, {"extra": "builtins.getEnv"}, {"hash": "sha256-fake"}]:
            with self.assertRaises(ValueError):
                u.normalized(path, json.dumps(pin | edit).encode())

    def test_geoip_normalizer_preserves_sources_and_release_bound_urls(self):
        name = "pkgs/byparr/geoip.json"
        old = (SOURCE / name).read_bytes()
        new = json.loads(old)
        new["release"] = "2026.11.12"
        new["url"] = "https://github.com/daijro/geoip-all-in-one/releases/download/2026.11.12/geoip-aio-all.mmdb.zip"
        u.validate_change(name, old, json.dumps(new).encode())
        new["url"] = "https://example.invalid/floating"
        with self.assertRaises(ValueError):
            u.validate_change(name, old, json.dumps(new).encode())

    def test_unincorporated_legacy_geoip_pr_is_preserved_without_replacement(self):
        path = "pkgs/byparr/geoip.json"
        pin = (SOURCE / path).read_bytes()
        pr = {"head": {"ref": "automation/geoip-previous", "sha": "b" * 40,
                       "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        with patch.object(u, "git", side_effect=["", "b" * 40, "c" * 40, path]), \
                patch.object(u.subprocess, "check_output", side_effect=[pin, pin]), \
                self.assertRaisesRegex(ValueError, "existing GeoIP PR"):
            u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"},
                                      [pr], "a" * 40, {path}, {})

    def test_incorporated_legacy_geoip_ancestry_does_not_block_next_pin_set(self):
        pr = {"head": {"ref": "automation/geoip-previous", "sha": "b" * 40,
                       "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        with patch.object(u, "git", side_effect=["", "b" * 40, "b" * 40, ""]):
            u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"},
                                      [pr], "a" * 40, {"pkgs/byparr/geoip.json"}, {})

    def test_unincorporated_legacy_horizon_pr_is_preserved(self):
        path = "pkgs/horizon/sources.json"
        pin = (SOURCE / path).read_bytes()
        pr = {"head": {"ref": "automation/horizon-previous", "sha": "b" * 40,
                       "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        with patch.object(u, "git", side_effect=["", "b" * 40, "c" * 40, path]), \
                patch.object(u.subprocess, "check_output", side_effect=[pin, pin]), \
                self.assertRaisesRegex(ValueError, "existing Horizon PR"):
            u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"}, [pr], "a" * 40, {path}, {})

    def test_incorporated_horizon_ancestry_allows_the_next_proposal(self):
        pr = {"head": {"ref": "automation/horizon-previous", "sha": "b" * 40,
                       "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        with patch.object(u, "git", side_effect=["", "b" * 40, "b" * 40, ""]):
            u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"}, [pr], "a" * 40, {"pkgs/horizon/sources.json"}, {})

    def test_horizon_head_change_and_manual_scope_fail_closed(self):
        pr = {"head": {"ref": "automation/horizon-previous", "sha": "b" * 40,
                       "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        for outputs, message in [(["", "c" * 40], "advanced"),
                                 (["", "b" * 40, "c" * 40, "pkgs/horizon/sources.json\nREADME.md"],
                                  "other source changes")]:
            with self.subTest(message=message), patch.object(u, "git", side_effect=outputs), \
                    self.assertRaisesRegex(ValueError, message):
                u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"}, [pr], "a" * 40, {"pkgs/horizon/sources.json"}, {})

    def test_held_or_foreign_horizon_pr_is_preserved_before_fetch(self):
        original = {"head": {"ref": "automation/horizon-previous", "sha": "b" * 40,
                             "repo": {"full_name": "fixture/catalog"}}, "base": {"ref": "main"}, "draft": False}
        for case in ["draft", "base", "repository"]:
            pr = copy.deepcopy(original)
            if case == "draft":
                pr["draft"] = True
            elif case == "base":
                pr["base"]["ref"] = "held"
            else:
                pr["head"]["repo"]["full_name"] = "other/catalog"
            with self.subTest(case=case), patch.object(u, "git") as git, \
                    self.assertRaisesRegex(ValueError, "held or manually owned Horizon"):
                u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"}, [pr], "a" * 40, {"pkgs/horizon/sources.json"}, {})
            git.assert_not_called()

    def test_unrelated_handler_does_not_fetch_legacy_horizon(self):
        pr = {"head": {"ref": "automation/horizon-previous"}}
        with patch.object(u, "git") as git:
            u.protect_legacy_package_prs({"repository": "fixture/catalog", "branch": "main", "remote": "fixture"}, [pr], "a" * 40, {PIN}, {})
        git.assert_not_called()

    def test_yaas_source_code_cannot_hide_inside_a_pin_update(self):
        text = (SOURCE / "pkgs/yaas/default.nix").read_bytes()
        u.validate_change("pkgs/yaas/default.nix", text, text.replace(b"2026-10-29", b"2026-11-01"))
        with self.assertRaises(ValueError):
            u.validate_change("pkgs/yaas/default.nix", text, text + b"\n# manual source work\n")

    def test_open_prs_are_paginated_and_repeated_pages_fail_closed(self):
        first = [{"number": number} for number in range(100)]
        with patch.object(u.forge, "api", side_effect=[first, [{"number": 100}]]) as api:
            self.assertEqual(len(u.open_prs({"repository": "fixture/catalog"})), 101)
        self.assertIn("page=2", api.call_args.args[2])
        with patch.object(u.forge, "api", side_effect=[first, first]), self.assertRaises(ValueError):
            u.open_prs({"repository": "fixture/catalog"})

    def test_pending_status_is_not_hidden_by_a_failed_context(self):
        with patch.object(u.forge, "api", side_effect=[{"check_runs": []}, [
            {"context": "failed", "state": "failure"}, {"context": "native", "state": "pending"}]]):
            self.assertTrue(u.checks_running({"repository": "fixture/catalog"}, "a" * 40))

    def test_old_pending_status_is_superseded_by_its_newer_success(self):
        with patch.object(u.forge, "api", side_effect=[{"check_runs": []}, [
            {"context": "native", "state": "success"}, {"context": "native", "state": "pending"}]]):
            self.assertFalse(u.checks_running({"repository": "fixture/catalog"}, "a" * 40))


if __name__ == "__main__":
    unittest.main()
