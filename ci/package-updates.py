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
spec = importlib.util.spec_from_file_location("generic_update", ROOT / "ci/generic-update.py")
generic = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generic)
GENERIC_SCRIPT = "ci/generic-update.py"
# Pin file -> declared generic entry, filled by configuration() from the trusted checkout.
GENERIC = {}
GENERIC_NAMES = {}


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
    GENERIC.clear()
    GENERIC_NAMES.clear()
    for name, declared in policy.get("generic", {}).items():
        generic.validate_entry(name, declared)
        if name in policy["handlers"]:
            raise ValueError("Duplicate package handler")
        policy["handlers"][name] = {"script": GENERIC_SCRIPT, "args": ["--package", name],
                                    "files": [declared["file"]]}
        GENERIC[declared["file"]] = declared
        GENERIC_NAMES[declared["file"]] = name
    files = []
    for name, entry in policy["handlers"].items():
        if not re.fullmatch(r"[a-z][a-z0-9-]+", name):
            raise ValueError("Invalid package handler")
        if entry["script"] == GENERIC_SCRIPT and entry["files"][0] in GENERIC:
            files.extend(entry["files"])
            continue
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
    if path in GENERIC:
        return generic.mask(GENERIC[path], content.decode())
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
            if "url" in pin and not re.fullmatch(r"https://dl\.playhorizon\.dev/objects/[0-9a-f]{64}", pin["url"]):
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
                        or not re.fullmatch(r"https://dl\.playhorizon\.dev/[A-Za-z0-9_.@+-]+/horizon-[A-Za-z0-9_.-]+", asset["url"])):
                    raise ValueError("Invalid Horizon binary asset")
        return "<generated Horizon pins>"
    raise ValueError("Unclassified generated pin path")


def validate_change(path, old, new):
    if normalized(path, old) != normalized(path, new):
        raise ValueError("Preserving manual source edits in " + path)


def dirty():
    changed = git("diff", "HEAD", "--no-renames", "--name-only").splitlines()
    return set(changed), set(git("ls-files", "--others", "--exclude-standard").splitlines())


def restore(keep):
    """Drop every change except the pins that earlier handlers completed."""
    changed, untracked = dirty()
    if changed - keep:
        git("checkout", "HEAD", "--", *sorted(changed - keep))
    for path in untracked:
        (ROOT / path).unlink()


# Checks that must pass before a handler's pins may be proposed: public closure
# policy, Horizon recipe evaluation and the real GeoIP asset fetches.
HORIZON_SYSTEMS = ("x86_64-linux", "aarch64-linux", "aarch64-darwin")
GEOIP_ASSETS = (".#packages.x86_64-linux.byparr.geoipMmdbZip",
                ".#packages.x86_64-linux.trawl.camoufox-bin.geoip")


def public_targets(wanted):
    policy = json.loads((ROOT / "ci/channels.json").read_text())
    return [".#" + target["attribute"] for targets in policy["targets"].values() for target in targets
            if target["visibility"] == "public" and wanted(target["attribute"].rsplit(".", 1)[-1])]


def gate_commands(name):
    closure = [sys.executable, str(ROOT / "ci/public-closure.py")]
    nix = ["--no-update-lock-file", "--no-write-lock-file"]
    if name == "geoip":
        targets = public_targets(lambda attr: attr in {"byparr", "trawl"}) + list(GEOIP_ASSETS)
        return [*([*closure, target] for target in targets), ["nix", "build", "--no-link", *nix, *GEOIP_ASSETS]]
    if name == "horizon":
        commands = []
        for system in HORIZON_SYSTEMS:
            apply = ('ps: builtins.mapAttrs (_: p: p.drvPath) (builtins.removeAttrs ps (builtins.filter '
                     '(n: !(builtins.elem "' + system + '" ps.${n}.meta.platforms)) (builtins.attrNames ps)))')
            commands.append(["nix", "eval", "--json", *nix, f".#legacyPackages.{system}.horizonPackages.packages",
                             "--apply", apply])
        return commands + [[*closure, target] for target in public_targets(lambda attr: attr.startswith("horizon"))]
    if name == "lightning":
        return [[*closure, target] for target in public_targets(lambda attr: attr == "lightning-matrix-client")]
    return []


def gate(name):
    for command in gate_commands(name):
        subprocess.run(command, cwd=ROOT, check=True, stdout=subprocess.DEVNULL, timeout=3600)


GATED = ("geoip", "horizon", "lightning")
GATE_CODE = {"ci/package-updates.py", "ci/public-closure.py", ".github/workflows/package-updates.yml"}


def pins_to_check(policy, changed):
    """Handlers whose proposal can be re-checked and whose files, or checks, changed."""
    names = []
    for name, entry in policy["handlers"].items():
        generic_entry = GENERIC.get(entry["files"][0])
        if generic_entry is None and name not in GATED:
            continue  # only their own tests and the native builds check these
        if (changed & set(entry["files"]) or name in GATED and changed & GATE_CODE
                # Prefetching a source is cheap: recheck them all when the handler changes.
                or generic_entry and generic_entry["hashes"] != "nix-update" and "ci/generic-update.py" in changed):
            names.append(name)
    return sorted(names)


def changed_since(base_ref):
    base = git("merge-base", base_ref, "HEAD")
    return set(git("diff", "--no-renames", "--name-only", base, "HEAD").splitlines())


def geoip_hashes():
    for path in sorted((ROOT / "pkgs").glob("*/geoip.json")):
        pin = json.loads(path.read_text())
        result = subprocess.run(["nix", "store", "prefetch-file", "--json", pin["url"]], cwd=ROOT,
                                check=True, text=True, stdout=subprocess.PIPE, timeout=3000)
        if json.loads(result.stdout)["hash"] != pin["hash"]:
            raise ValueError("Committed hash differs from upstream: " + str(path.relative_to(ROOT)))


def check_pins(names):
    """Run each handler's gates and hash checks on the checkout; report every failure."""
    policy, _, _ = configuration()
    failed = []
    for name in names:
        entry = policy["handlers"][name]
        print("Checking " + name, flush=True)
        try:
            if name == "geoip":
                geoip_hashes()
            elif entry["files"][0] in GENERIC:
                generic.check_hashes(GENERIC[entry["files"][0]])
            gate(name)
        except Exception as error:
            failed.append(name)
            print(f"::error::Pin checks failed for {name}: {forge.failure_detail(error)}", flush=True)
    if failed:
        raise ValueError("Pin checks failed: " + " ".join(failed))


def run_handler(entry, snapshot, frozen, before, done):
    script = [sys.executable, str(ROOT / entry["script"]), *entry.get("args", [])]
    # Resolve once, then apply that exact snapshot. Discovery cannot chase
    # a moving upstream while coordinated hashes are being regenerated.
    if frozen:
        if snapshot.is_symlink() or not snapshot.is_file():
            raise ValueError("Missing frozen handler snapshot")
        subprocess.run([*script, "--snapshot", str(snapshot)], cwd=ROOT, check=True, timeout=1800)
    else:
        subprocess.run([*script, "--write-snapshot", str(snapshot)], cwd=ROOT, check=True, timeout=1800)
    result = subprocess.run([*script, "--snapshot", str(snapshot), "--apply"], cwd=ROOT,
                            check=True, text=True, capture_output=True, timeout=3600)
    report = json.loads(result.stdout)
    changed, untracked = dirty()
    changed -= done
    if untracked or not changed <= set(entry["files"]):
        raise ValueError("Updater changed files outside its declared pin scope")
    changes = {}
    for path in sorted(changed):
        candidate = ROOT / path
        if candidate.is_symlink() or not candidate.is_file():
            raise ValueError("Updater removed or replaced a pin file")
        new = candidate.read_bytes()
        if len(new) > 4 * 1024 * 1024:
            raise ValueError("Oversize generated pin file")
        validate_change(path, before[path], new)
        changes[path] = {"oldSHA256": digest(before[path]), "newSHA256": digest(new),
                         "content": base64.b64encode(new).decode()}
    return report, changes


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
    reports, failed, files = {}, {}, {}
    with tempfile.TemporaryDirectory(prefix="package-discovery-") as directory:
        for name, entry in handlers.items():
            forge.phase("discover-" + name)
            snapshot = (snapshots or Path(directory)) / (name + ".json")
            try:
                report, changes = run_handler(entry, snapshot, bool(snapshots), before, set(files))
                gate(name)
            except Exception as error:
                # One broken upstream or recipe must not block the other pins.
                restore(set(files))
                failed[name] = forge.failure_detail(error)
                print(f"Package handler {name} left out: {failed[name]}", file=sys.stderr)
                continue
            reports[name] = report
            files.update(changes)
    if git("rev-parse", "HEAD^{commit}") != base:
        raise ValueError("Source ref changed during package discovery")
    value = {"version": 1, "repository": rules["repository"], "base": base,
             "files": files, "reports": reports, "failed": failed}
    proposal.write_text(json.dumps(value, indent=2) + "\n")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as output:
            output.write("changed=" + str(bool(files)).lower() + "\n")
            output.write("failed=" + " ".join(sorted(failed)) + "\n")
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


def report_block(failed, reports):
    """The PR text's data, inside one JSON fence so that no Markdown in it is read.

    Failure reasons and versions can carry upstream text. JSON keeps every line
    break inside a string escaped, so no value can close the fence.
    """
    value = {"failed": {name: str(reason)[:400] for name, reason in sorted(failed.items())
                        if re.fullmatch(r"[a-z][a-z0-9-]+", name)},
             "reports": reports}
    note = ("Updaters listed under `failed` were left out; their pins are unchanged.\n\n"
            if value["failed"] else "")
    return note + "```json\n" + json.dumps(value, indent=2) + "\n```\n\n"


def load_proposal(proposal):
    """Read a data-only proposal and check it against this checkout."""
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
    return rules, allowed, value, base, files


def verify(proposal, output):
    """Resolve every generic target from upstream again, with a read-only token.

    This runs apart from publication so that no lookup ever carries a token that
    can write. A package that does not match is dropped, not the whole proposal.
    Hashes are not looked at here; the gate job checks them on the PR.
    """
    _, _, value, _, files = load_proposal(proposal)
    failed = dict(value.get("failed", {}))
    reports = dict(value.get("reports", {}))
    for path in sorted(set(files) & set(GENERIC)):
        name = GENERIC_NAMES[path]
        forge.phase("discover-" + name)
        try:
            # The proposal is data from another job: resolve the target again.
            generic.verify(GENERIC[path], (ROOT / path).read_text(), files[path].decode())
        except Exception as error:
            del value["files"][path]
            reports.pop(name, None)
            failed[name] = forge.failure_detail(error)
            print(f"::warning::Package {name} dropped before publication: {failed[name]}", file=sys.stderr)
    output.write_text(json.dumps(dict(value, failed=failed, reports=reports), indent=2) + "\n")
    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as stream:
            stream.write("sha256=" + digest(output.read_bytes()) + "\n")


def publish(proposal, expected=None):
    """Publish a verified proposal; `expected` is the digest the verify job reported."""
    if expected is not None and (proposal.is_symlink() or digest(proposal.read_bytes()) != expected):
        raise ValueError("Proposal is not the one the verify job checked")
    rules, allowed, value, base, files = load_proposal(proposal)
    failed = value.get("failed", {})
    reports = value.get("reports", {})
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
            # A PR whose required runs never started gets them from a fresh push.
            same_pins = bool(head) and git("rev-parse", head + "^{tree}") == tree
            restart = same_pins and bool(current) and forge.needs_fresh_push(rules, prefix, head, BRANCH)
            pushed = not same_pins or restart
            if pushed:
                parents = ["-p", base]
                if head and git("merge-base", head, base) != head:
                    parents = ["-p", head, *parents]
                new_head = git("-c", "user.name=Package updater", "-c", "user.email=package-updater@monke.fail",
                               "commit-tree", tree, *parents, "-m", "Update maintained package source pins",
                               *(["-m", forge.RESTART_NOTE] if restart else []))
                if remote_head(rules, env) != head:
                    raise ValueError("Routine branch advanced; preserving concurrent work")
                # Like the maintained input publisher, retain the old head and
                # canonical base as parents. No force push or history rewrite.
                git("-c", "credential.helper=", "push", rules["remote"], new_head + ":refs/heads/" + BRANCH, env=env)
                head = new_head
    body = ("Deterministic package discovery and coordinated source/hash regeneration. "
            "**The `package-gate` result for this exact head must be green before merging.** It re-runs the "
            "GeoIP, Horizon and Lightning gates and recomputes GeoIP and generic pin hashes. It does not "
            "recompute CodexBar, YAAS, Black Glass, Lightning, Horizon or Retro Rewind hashes; Retro Rewind "
            "is not built before merging (its workflow runs on main). Never merged automatically. "
            "Required native builds, independent review, cache verification and normal channel gates remain separate. "
            "No activation is performed.\n\n" + report_block(failed, reports) + MARKER)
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
    print(current.get("html_url", "Routine package PR updated"))
    return head


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=["prepare", "verify", "publish", "gate"])
    parser.add_argument("--proposal", type=Path)
    parser.add_argument("--output", type=Path, help="Where verify writes the checked proposal")
    parser.add_argument("--expect-sha256", help="Digest of the checked proposal, required to publish")
    parser.add_argument("--snapshots", type=Path, help="Reuse an already frozen target set for reproducible preparation")
    parser.add_argument("--handler", default="all", help="Prepare one registered handler, or all")
    parser.add_argument("--check", nargs="+", help="gate: handlers to check")
    parser.add_argument("--list-since", help="gate: list handlers to check for changes since this ref")
    args = parser.parse_args()
    try:
        if args.action != "gate" and not args.proposal:
            raise ValueError("This action needs --proposal")
        if args.action == "gate":
            if args.list_since:
                names = " ".join(pins_to_check(configuration()[0], changed_since(args.list_since)))
                print("handlers=" + names)
                if os.environ.get("GITHUB_OUTPUT"):
                    with open(os.environ["GITHUB_OUTPUT"], "a") as output:
                        output.write("handlers=" + names + "\n")
            else:
                check_pins(args.check or [])
        elif args.action == "prepare":
            prepare(args.proposal, args.snapshots, args.handler)
        elif args.snapshots or args.handler != "all":
            raise ValueError("Snapshots apply only to preparation")
        elif args.action == "verify":
            if not args.output:
                raise ValueError("verify needs --output")
            verify(args.proposal, args.output)
        else:
            if not args.expect_sha256:
                raise ValueError("publish needs the digest of a verified proposal")
            publish(args.proposal, args.expect_sha256)
    except Exception as error:
        print("Package update failed: " + forge.failure_detail(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
