#!/usr/bin/env python3
"""Prepare data-only package pins; publish one preserved, reviewed routine PR."""
import argparse
import base64
import hashlib
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
BRANCH = "automation/package-updates"
MARKER = "<!-- maintained-package-updates -->"
SHA = re.compile(r"[0-9a-f]{40}")
SRI = re.compile(r"sha256-[A-Za-z0-9+/]{43}=")
SEMVER = re.compile(r"\d+\.\d+\.\d+")
DATED = re.compile(r"0-unstable-\d{4}-\d{2}-\d{2}")
spec = importlib.util.spec_from_file_location("package_forge", ROOT / "ci/automation-forge.py")
forge = importlib.util.module_from_spec(spec)
spec.loader.exec_module(forge)
channel = forge.channel


def git(*args, env=None):
    return channel.run("git", *args, env=env)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def configuration():
    policy = json.loads((ROOT / "ci/package-updates.json").read_text())
    rules = json.loads((ROOT / "ci/channels.json").read_text())
    if policy.get("version") != 1 or not policy.get("handlers"):
        raise ValueError("Missing package handler policy")
    if (rules.get("forge") != "github" or rules.get("repository") != "dweee/dave-packages"
            or rules.get("branch") != "main"
            or rules.get("remote") != "https://github.com/dweee/dave-packages.git"):
        raise ValueError("Unreviewed package publication destination")
    # Input handlers share the existing input PR publisher, never the data-only
    # package proposal channel. Validate their maintained inventory separately.
    for name, entry in policy.get("inputHandlers", {}).items():
        tracking = json.loads((ROOT / "ci/tracking-inputs.json").read_text())["inputs"]
        if (name not in tracking or entry.get("script") != f"pkgs/{name}/update.py"
                or entry.get("files") != list(forge.INPUT_FILES)
                or entry.get("publication") != "ci/automation-forge.py inputs"):
            raise ValueError("Invalid input handler inventory")
    files = []
    for name, entry in policy["handlers"].items():
        if not re.fullmatch(r"[a-z][a-z0-9-]+", name):
            raise ValueError("Invalid package handler")
        if ".." in entry["script"] or (entry["script"] != "scripts/update-geoip.py" and not re.fullmatch(r"pkgs/[a-z0-9._/-]+[.]py", entry["script"])):
            raise ValueError("Invalid package updater script")
        for path in entry["files"]:
            if not re.fullmatch(r"pkgs/[a-z0-9._/-]+[.][a-z]+", path) or ".." in path:
                raise ValueError("Invalid package updater path")
        files.extend(entry["files"])
    if len(files) != len(set(files)):
        raise ValueError("Handlers must have disjoint generated files")
    return policy, rules, set(files)


def normalized(path, content):
    """Allow data changes, never executable changes hidden in a routine pin PR."""
    if path == "pkgs/yaas/default.nix":
        text = content.decode()
        for name, valid in [("version", DATED), ("rev", SHA), ("hash", SRI), ("cargoHash", SRI)]:
            pattern = re.compile(r'\b' + name + r' = "([^"\n]+)";')
            found = list(pattern.finditer(text))
            if len(found) != 1 or not valid.fullmatch(found[0][1]):
                raise ValueError("Unrecognized generated YAAS pin")
            text = pattern.sub(name + ' = "<generated>";', text, count=1)
        return text
    value = json.loads(content)
    geoip = {"pkgs/byparr/geoip.json": ("daijro/geoip-all-in-one", "geoip-aio-all.mmdb.zip"),
             "pkgs/trawl/geoip.json": ("P3TERX/GeoLite.mmdb", "GeoLite2-City.mmdb")}
    if path in geoip:
        repo, asset = geoip[path]
        if (set(value) != {"repo", "asset", "release", "url", "hash"}
                or (value["repo"], value["asset"]) != (repo, asset)
                or not re.fullmatch(r"\d{4}\.\d{2}\.\d{2}", value["release"])
                or not SRI.fullmatch(value["hash"])
                or value["url"] != f'https://github.com/{repo}/releases/download/{value["release"]}/{asset}'):
            raise ValueError("Invalid generated GeoIP pin")
        return "<generated GeoIP pin>"
    if path == "pkgs/yaas/pubspec.lock.json":
        if set(value) != {"packages", "sdks"} or not all(isinstance(v, dict) for v in value.values()):
            raise ValueError("Unexpected Flutter lock schema")
        return "<generated Flutter dependency lock>"
    if path == "pkgs/codexbar/cli-pin.json":
        if (set(value) != {"version", "revision", "hash", "swiftpmDepsHash"} or not SEMVER.fullmatch(value["version"])
                or not SHA.fullmatch(value["revision"]) or not SRI.fullmatch(value["hash"])
                or not SRI.fullmatch(value["swiftpmDepsHash"])):
            raise ValueError("Unexpected CodexBar source pin schema")
        return "<generated CodexBar source pin>"
    if path == "pkgs/retro-rewind-pack/pin.json":
        if set(value) != {"version", "hash"} or not SEMVER.fullmatch(value["version"]) or not SRI.fullmatch(value["hash"]):
            raise ValueError("Unexpected Retro Rewind pin schema")
        return "<generated Retro Rewind pin>"
    if path == "pkgs/lightning/pin.json":
        if (set(value) != {"version", "revision", "hash"} or not SEMVER.fullmatch(value["version"])
                or not SHA.fullmatch(value["revision"]) or not SRI.fullmatch(value["hash"])):
            raise ValueError("Unexpected Lightning source manifest")
        return "<generated Lightning source manifest>"
    if path == "pkgs/blackglass/pin.json":
        if (set(value) != {"version", "revision", "hash"} or not DATED.fullmatch(value["version"])
                or not SHA.fullmatch(value["revision"]) or not SRI.fullmatch(value["hash"])):
            raise ValueError("Unexpected Black Glass pin schema")
        return "<generated Black Glass pin>"
    if path == "pkgs/horizon/sources.json":
        if set(value) != {"launcher", "game", "bin", "mixins", "updated"}:
            raise ValueError("Unexpected Horizon pin schema")
        for group, channels in [("launcher", {"stable", "head"}), ("game", {"stable", "unstable", "head"})]:
            if set(value[group]) != channels:
                raise ValueError("Incomplete Horizon source channels")
        for pin in [*value["launcher"].values(), *value["game"].values(), value["mixins"]]:
            if (not {"version", "rev", "hash", "cargoHash"} <= set(pin)
                    or not set(pin) <= {"version", "rev", "hash", "cargoHash", "release", "nightly", "url"}
                    or not SHA.fullmatch(pin["rev"]) or not SRI.fullmatch(pin["hash"])
                    or not SRI.fullmatch(pin["cargoHash"])):
                raise ValueError("Invalid Horizon source pin")
        # Nightly source archives come by digest from the signed releases list's objects.
        for pin in [value["game"]["stable"], value["game"]["unstable"]]:
            if "url" in pin and not re.fullmatch(r"https://dl\.playhorizon\.dev/(?:r2/)?objects/[0-9a-f]{64}", pin["url"]):
                raise ValueError("Invalid Horizon source archive")
        if any("url" in pin for pin in [*value["launcher"].values(), value["game"]["head"], value["mixins"]]):
            raise ValueError("Invalid Horizon source archive")
        if set(value["bin"]) != {"stable", "unstable", "launcher"}:
            raise ValueError("Unexpected Horizon binary channels")
        for label in ["stable", "unstable"]:
            entry = value["bin"][label]
            if set(entry) != {"version", "tag", "rev", "game", "server"} or not SHA.fullmatch(entry["rev"]):
                raise ValueError("Invalid Horizon binary channel")
        if set(value["bin"]["launcher"]) != {"version", "assets"}:
            raise ValueError("Invalid Horizon launcher assets")
        groups = [value["bin"]["launcher"]["assets"]]
        groups += [value["bin"][c][k] for c in ["stable", "unstable"] for k in ["game", "server"]]
        for assets in groups:
            if not set(assets) <= {"x86_64-linux", "aarch64-darwin", "x86_64-darwin"}:
                raise ValueError("Unsupported Horizon binary platform")
            for asset in assets.values():
                if (not {"url", "hash"} <= set(asset) <= {"url", "hash", "version"}
                        or not DATED.fullmatch(asset.get("version", "0-unstable-2000-01-01"))
                        or not SRI.fullmatch(asset["hash"])
                        or not re.fullmatch(r"https://dl\.playhorizon\.dev/(?:r2/)?[A-Za-z0-9_.@+-]+/horizon-[A-Za-z0-9_.-]+", asset["url"])):
                    raise ValueError("Invalid Horizon binary asset")
        return "<generated Horizon pins>"
    raise ValueError("Unclassified generated pin path")


def validate_change(path, old, new):
    if normalized(path, old) != normalized(path, new):
        raise ValueError("Preserving manual source edits in " + path)


def prepare(proposal, snapshots=None, handler="all"):
    policy, rules, allowed = configuration()
    handlers = policy["handlers"]
    if handler != "all":
        if handler not in handlers:
            raise ValueError("Unknown package handler")
        handlers = {handler: handlers[handler]}
        allowed = set(handlers[handler]["files"])
    if git("status", "--porcelain", "--untracked-files=all"):
        raise ValueError("Package preparation requires a clean checkout")
    base = git("rev-parse", "HEAD^{commit}")
    before = {name: (ROOT / name).read_bytes() for name in allowed}
    reports = {}
    with tempfile.TemporaryDirectory(prefix="package-discovery-") as directory:
        for name, entry in handlers.items():
            forge.phase("discover-" + name)
            snapshot = (snapshots or Path(directory)) / (name + ".json")
            script = [sys.executable, str(ROOT / entry["script"])]
            # Resolve once, then apply that exact snapshot. Discovery cannot chase
            # a moving upstream while coordinated hashes are being regenerated.
            if snapshots:
                if snapshot.is_symlink() or not snapshot.is_file():
                    raise ValueError("Missing frozen handler snapshot: " + name)
                subprocess.run([*script, "--snapshot", str(snapshot)], cwd=ROOT, check=True, timeout=1800)
            else:
                subprocess.run([*script, "--write-snapshot", str(snapshot)], cwd=ROOT, check=True, timeout=1800)
            result = subprocess.run([*script, "--snapshot", str(snapshot), "--apply"], cwd=ROOT,
                                    check=True, text=True, capture_output=True, timeout=3600)
            reports[name] = json.loads(result.stdout)
    changed = git("diff", "HEAD", "--no-renames", "--name-only").splitlines()
    untracked = git("ls-files", "--others", "--exclude-standard").splitlines()
    if untracked or not set(changed) <= allowed:
        raise ValueError("Updater changed files outside its declared pin scope")
    files = {}
    for path in changed:
        candidate = ROOT / path
        if candidate.is_symlink() or not candidate.is_file():
            raise ValueError("Updater removed or replaced a pin file")
        new = candidate.read_bytes()
        if len(new) > 4 * 1024 * 1024:
            raise ValueError("Oversize generated pin file")
        validate_change(path, before[path], new)
        files[path] = {"oldSHA256": digest(before[path]), "newSHA256": digest(new),
                       "content": base64.b64encode(new).decode()}
    if git("rev-parse", "HEAD^{commit}") != base:
        raise ValueError("Source ref changed during package discovery")
    value = {"version": 1, "repository": rules["repository"], "base": base,
             "files": files, "reports": reports}
    proposal.write_text(json.dumps(value, indent=2) + "\n")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write("changed=" + str(bool(files)).lower() + "\n")
    return value


def open_prs(rules):
    result, seen, page = [], set(), 1
    while True:
        batch = forge.api(rules, "GET", f'/repos/{rules["repository"]}/pulls?state=open&per_page=100&page={page}')
        if not isinstance(batch, list) or any(item["number"] in seen for item in batch):
            raise ValueError("Incomplete open PR pagination")
        if len({item["number"] for item in batch}) != len(batch):
            raise ValueError("Repeated PR pagination")
        result.extend(batch)
        seen.update(item["number"] for item in batch)
        if len(batch) < 100:
            return result
        page += 1


def branch_is_generated(base, head, allowed):
    ancestor = git("merge-base", base, head)
    names = git("diff", "--no-renames", "--name-only", ancestor, head).splitlines()
    if not set(names) <= allowed:
        return False
    try:
        authors = git("log", base + ".." + head, "--format=%an <%ae>").splitlines()
        if any(author != "Package updater <package-updater@monke.fail>" for author in authors):
            return False
        for name in names:
            for revision in [ancestor, head]:
                if not git("ls-tree", revision, "--", name).startswith("100644 blob "):
                    return False
            old = subprocess.check_output(["git", "show", ancestor + ":" + name], cwd=ROOT)
            new = subprocess.check_output(["git", "show", head + ":" + name], cwd=ROOT)
            validate_change(name, old, new)
    except (ValueError, TypeError, KeyError, subprocess.CalledProcessError):
        return False
    return True


def checks_running(rules, head):
    prefix = "/repos/" + rules["repository"] + "/commits/" + head
    page = 1
    while True:
        result = forge.api(rules, "GET", prefix + f"/check-runs?per_page=100&page={page}")
        runs = result["check_runs"]
        if any(item.get("status") != "completed" for item in runs):
            return True
        if len(runs) < 100:
            break
        page += 1
    # The statuses endpoint is newest-first; only the newest state of each
    # context is effective. A failed context does not hide another pending one.
    seen, page = set(), 1
    while True:
        batch = forge.api(rules, "GET", prefix + f"/statuses?per_page=100&page={page}")
        for item in batch:
            if item["context"] not in seen:
                seen.add(item["context"])
                if item["state"] == "pending":
                    return True
        if len(batch) < 100:
            return False
        page += 1


def remote_head(rules, env):
    output = git("ls-remote", "--heads", rules["remote"], "refs/heads/" + BRANCH, env=env)
    if not output:
        return None
    fields = output.split()
    if len(fields) != 2 or not SHA.fullmatch(fields[0]) or fields[1] != "refs/heads/" + BRANCH:
        raise ValueError("Unexpected routine branch reference")
    return fields[0]


def protect_legacy_package_prs(rules, prs, base, files, env):
    """Preserve unincorporated proposals from the legacy package publishers."""
    families = [
        ("GeoIP", "automation/geoip-", {"pkgs/byparr/geoip.json", "pkgs/trawl/geoip.json"}),
        ("Horizon", "automation/horizon-", {"pkgs/horizon/sources.json"}),
    ]
    for label, prefix, legacy_files in families:
        if legacy_files.intersection(files):
            protect_legacy_pr_family(rules, prs, base, env, label, prefix, legacy_files)


def protect_legacy_pr_family(rules, prs, base, env, label, prefix, legacy_files):
    for pr in prs:
        ref = pr.get("head", {}).get("ref", "")
        if not ref.startswith(prefix):
            continue
        if (pr.get("draft") or pr["base"]["ref"] != rules["branch"]
                or pr["head"].get("repo", {}).get("full_name", "").lower() != rules["repository"].lower()):
            raise ValueError(f"Preserving held or manually owned {label} PR")
        git("fetch", "--no-tags", rules["remote"], "refs/heads/" + ref, env=env)
        head = git("rev-parse", "FETCH_HEAD")
        if head != pr["head"]["sha"]:
            raise ValueError(f"{label} PR advanced during verification")
        ancestor = git("merge-base", base, head)
        names = git("diff", "--no-renames", "--name-only", ancestor, head).splitlines()
        if not set(names) <= legacy_files:
            raise ValueError(f"Preserving {label} PR with other source changes")
        for name in names:
            old = subprocess.check_output(["git", "show", ancestor + ":" + name], cwd=ROOT)
            new = subprocess.check_output(["git", "show", head + ":" + name], cwd=ROOT)
            validate_change(name, old, new)
        if ancestor != head:
            raise ValueError(f"Preserving existing {label} PR; incorporate its reviewed ancestry before publishing another")


def publish(proposal):
    _, rules, allowed = configuration()
    if proposal.is_symlink() or proposal.stat().st_size > 16 * 1024 * 1024:
        raise ValueError("Invalid data-only package proposal")
    value = json.loads(proposal.read_text())
    base = git("rev-parse", "HEAD^{commit}")
    if (value.get("version") != 1 or value.get("repository") != rules["repository"]
            or value.get("base") != base or not SHA.fullmatch(base)
            or not isinstance(value.get("files"), dict) or not set(value["files"]) <= allowed):
        raise ValueError("Proposal differs from the trusted canonical checkout")
    if git("status", "--porcelain", "--untracked-files=all"):
        raise ValueError("Package publication requires a clean checkout")
    files = {}
    for path, entry in value["files"].items():
        old = (ROOT / path).read_bytes()
        new = base64.b64decode(entry["content"], validate=True)
        if len(new) > 4 * 1024 * 1024 or digest(old) != entry["oldSHA256"] or digest(new) != entry["newSHA256"]:
            raise ValueError("Package pin content hash mismatch")
        validate_change(path, old, new)
        files[path] = new
    if not files:
        print("All package pins are unchanged")
        return None
    prefix = "/repos/" + rules["repository"]
    canonical = forge.api(rules, "GET", prefix + "/branches/" + rules["branch"])["commit"]["sha"]
    if canonical != base:
        raise ValueError("Canonical base advanced; prepare a fresh proposal")
    prs = open_prs(rules)
    matching = [pr for pr in prs if pr.get("head", {}).get("ref") == BRANCH]
    if len(matching) > 1:
        raise ValueError("Preserving ambiguous routine PRs")
    current = matching[0] if matching else None
    if current and (MARKER not in (current.get("body") or "") or current["base"]["ref"] != rules["branch"]
                    or current["head"].get("repo", {}).get("full_name", "").lower() != rules["repository"].lower()):
        raise ValueError("Preserving a manually owned branch or PR")
    with tempfile.TemporaryDirectory(prefix="package-publish-") as directory:
        with channel.build_environment(dict(os.environ, CHANNEL_TOKEN=os.environ["AUTOMATION_TOKEN"])):
            env = channel.git_env(directory)
            protect_legacy_package_prs(rules, prs, base, files, env)
            head = remote_head(rules, env)
            if current and current["head"]["sha"] != head:
                raise ValueError("Routine PR head changed during verification")
            if head:
                git("fetch", "--no-tags", rules["remote"], "refs/heads/" + BRANCH, env=env)
                if not branch_is_generated(base, head, allowed):
                    raise ValueError("Preserving routine branch with manual source changes")
                if current and checks_running(rules, head):
                    print("Preserving the current routine PR while its checks execute")
                    return head
            for path, content in files.items():
                (ROOT / path).write_bytes(content)
            git("add", "--", *files)
            tree = git("write-tree")
            pushed = not head or git("rev-parse", head + "^{tree}") != tree
            if pushed:
                parents = ["-p", base]
                if head and git("merge-base", head, base) != head:
                    parents = ["-p", head, *parents]
                new_head = git("-c", "user.name=Package updater", "-c", "user.email=package-updater@monke.fail",
                               "commit-tree", tree, *parents, "-m", "Update maintained package source pins")
                if remote_head(rules, env) != head:
                    raise ValueError("Routine branch advanced; preserving concurrent work")
                # Like the maintained input publisher, retain the old head and
                # canonical base as parents. No force push or history rewrite.
                git("-c", "credential.helper=", "push", rules["remote"], new_head + ":refs/heads/" + BRANCH, env=env)
                head = new_head
    body = ("Deterministic package discovery and coordinated source/hash regeneration. "
            "Required native builds, independent review, cache verification and normal channel gates remain separate. "
            "No activation is performed.\n\n```json\n" + json.dumps(value.get("reports", {}), indent=2) + "\n```\n\n" + MARKER)
    if current:
        # The branch can be updated before GitHub refreshes the PR. Retry
        # only reads of our own previous head, never a write or a third SHA.
        delays = iter((1, 2, 4, 8))
        while True:
            fresh = forge.api(rules, "GET", prefix + "/pulls/" + str(current["number"]))
            if (fresh.get("state") != "open" or fresh["base"]["ref"] != rules["branch"]
                    or fresh["head"]["ref"] != BRANCH
                    or fresh["head"]["repo"]["full_name"].lower() != rules["repository"].lower()):
                raise ValueError("Routine PR identity changed after branch publication")
            if fresh["head"]["sha"] == head:
                break
            delay = next(delays, None)
            if not pushed or fresh["head"]["sha"] != current["head"]["sha"] or delay is None:
                raise ValueError("Routine PR changed after branch publication")
            print("Waiting for the routine PR to reflect the pushed branch", flush=True)
            time.sleep(delay)
        if pushed:
            forge.api(rules, "POST", prefix + "/issues/" + str(current["number"]) + "/comments",
                      {"body": "Updated this routine PR in place at `" + head + "`; prior head and current canonical base are retained.\n\n" + body})
        forge.api(rules, "PATCH", prefix + "/pulls/" + str(current["number"]), {"body": body})
    else:
        current = forge.api(rules, "POST", prefix + "/pulls",
                            {"title": "Update maintained package sources", "head": BRANCH, "base": rules["branch"], "body": body})
    checks = dict(rules, inputCheckWorkflows=list(dict.fromkeys(
        [*rules.get("inputCheckWorkflows", []), "package-updates.yml"])))
    forge.dispatch_input_checks(checks, prefix, {"head": {"ref": BRANCH, "sha": head}})
    print(current.get("html_url", "Routine package PR updated"), flush=True)
    if os.environ.get("AUTOMATION_STATUS_TOKEN"):
        publish_test_status(rules, prefix, current["number"], head)
    return head


def publish_test_status(rules, prefix, number, head, *, timeout=1500):
    """Copy the dispatched `test` job's result to the commit status that the ruleset requires.

    GitHub holds the pull_request run of a PR that GITHUB_TOKEN opened until a
    person approves it, and a dispatched check run does not satisfy a ruleset.
    """
    token = os.environ["AUTOMATION_STATUS_TOKEN"]
    forge.phase("wait-package-check")
    endpoint = (prefix + "/actions/workflows/pr-checks.yml/runs?head_sha=" + head
                + "&event=workflow_dispatch&branch=" + BRANCH.replace("/", "%2F") + "&per_page=20")

    def newest():
        runs = [run for run in forge.api(rules, "GET", endpoint)["workflow_runs"]
                if run.get("head_sha") == head and run.get("head_branch") == BRANCH
                and run.get("event") == "workflow_dispatch"]
        return max(runs, key=lambda run: run["id"], default=None)

    def result(run):
        """What identifies one finished attempt; None while it is missing or unfinished."""
        if not run or run.get("status") != "completed":
            return None
        return run["id"], run["run_attempt"], run.get("conclusion")

    def owned():
        live = forge.api(rules, "GET", prefix + "/pulls/" + str(number))
        source = live.get("head") or {}
        return (live.get("state") == "open" and (live.get("base") or {}).get("ref") == rules["branch"]
                and MARKER in (live.get("body") or "") and source.get("ref") == BRANCH and source.get("sha") == head
                and ((source.get("repo") or {}).get("full_name") or "").lower() == rules["repository"].lower())

    def post(state, description, run):
        forge.phase("publish-package-check")
        forge.api(rules, "POST", prefix + "/statuses/" + head, {
            "context": "test", "state": state, "description": description,
            "target_url": "https://github.com/" + rules["repository"] + "/actions/runs/" + str(run["id"])}, token=token)

    deadline = time.monotonic() + timeout
    while True:
        run = newest()
        judged = result(run)
        if judged:
            jobs = forge.api(rules, "GET", prefix + "/actions/runs/" + str(run["id"]) + "/attempts/"
                             + str(run["run_attempt"]) + "/jobs?per_page=100")["jobs"]
            tests = [job for job in jobs if job.get("name") == "test" and job.get("head_sha") == head]
            # A skipped or missing job ran nothing and is never reported as success.
            passed = (run.get("conclusion") == "success" and len(tests) == 1
                      and tests[0].get("conclusion") == "success")
            if not owned():
                print("The routine PR moved on; not reporting a status for its previous head")
                return
            # A rerun can start while its predecessor's jobs are read. Ask for the
            # newest attempt last, so that nothing but the report follows the answer.
            if result(newest()) == judged:
                post("success" if passed else "failure",
                     ("Passed" if passed else "Not passed") + " on the exact package update head", run)
                if result(newest()) == judged:
                    if passed:
                        return
                    raise ValueError("The package update test did not pass")
                # The rerun started during the report itself: withdraw it and wait. Not
                # with `pending`: after a timeout checks_running() would see that for
                # good and never publish again. The rerun's own check run gates it.
                post("failure", "Replaced by a newer attempt", run)
        if time.monotonic() >= deadline:
            raise ValueError("Timed out waiting for the package update test")
        time.sleep(20)


def failure_detail(error):
    """The fixed category plus a short, redacted reason that says what to repair."""
    detail = forge.failure_detail(error)
    if isinstance(error, subprocess.CalledProcessError):
        # The arguments can name temporary paths; the updater's last error line is the reason.
        lines = [line.strip() for line in (error.stderr or "").splitlines() if line.strip()]
        errors = [line for line in lines if re.match(r"(?:[A-Za-z_.]*(?:Error|Exception)|error|fatal)\b", line)]
        reason = (errors or lines or ["exit " + str(error.returncode)])[-1]
    elif isinstance(error, (ValueError, subprocess.TimeoutExpired)):
        reason = "time limit exceeded" if isinstance(error, subprocess.TimeoutExpired) else str(error)
    else:
        return detail
    reason = channel.redact(" ".join(reason.split()))[:300]
    return detail + (": " + reason if reason and reason not in detail else "")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "publish"])
    parser.add_argument("--proposal", type=Path, required=True)
    parser.add_argument("--snapshots", type=Path, help="Reuse an already frozen target set for reproducible preparation")
    parser.add_argument("--handler", default="all", help="Prepare one registered handler, or all")
    args = parser.parse_args()
    try:
        if args.action == "prepare":
            prepare(args.proposal, args.snapshots, args.handler)
        else:
            if args.snapshots or args.handler != "all":
                raise ValueError("Snapshots apply only to preparation")
            publish(args.proposal)
    except Exception as error:
        print("Package update failed: " + failure_detail(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
