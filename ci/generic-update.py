#!/usr/bin/env python3
"""One handler for plain GitHub pins declared under "generic" in package-updates.json.

Discovery freezes a version (and commit, for branch tracking) in a snapshot.
Applying it edits only literal pin fields and recomputes their hashes:

  github      source hash of the GitHub repository at the new tag or commit
  url         hash of the release asset named by the "url" template
  nix-update  source and dependency hashes through nix-update --version=skip
"""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from urllib.parse import urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
VERSION = r"[0-9][0-9A-Za-z.+_-]*"
SHA = r"[0-9a-f]{40}"
SRI = r"sha256-[A-Za-z0-9+/]{43}="
DATE = r"(?:\d{4}-\d{2}-\d{2}|\d{8})"
FIELDS = {"version": "(?:" + VERSION + "|[A-Za-z-]*unstable-" + DATE + ")",
          "rev": "(?:" + SHA + "|v?[0-9][0-9A-Za-z.+_-]*)", "tag": r"[0-9A-Za-z][0-9A-Za-z.+_-]*",
          "hash": SRI, "sha256": SRI, "cargoHash": SRI, "vendorHash": SRI, "npmDepsHash": SRI}


def validate_entry(name, entry):
    if (not re.fullmatch(r"[a-z][a-z0-9-]+", name)
            or not re.fullmatch(r"pkgs/[a-z0-9._/-]+[.]nix", entry.get("file", "")) or ".." in entry["file"]
            or not re.fullmatch(r"[\w.-]+/[\w.-]+", entry.get("repo", ""))
            or entry.get("track") not in {"release", "head"}
            or entry.get("hashes") not in {"github", "url", "nix-update"}
            or not re.fullmatch(r"[A-Za-z_-]*", entry.get("prefix", ""))):
        raise ValueError("Invalid generic package entry: " + name)
    if entry["hashes"] == "url":
        if entry["track"] != "release" or not entry.get("url", "").startswith(
                "https://github.com/" + entry["repo"] + "/releases/download/"):
            raise ValueError("Invalid release asset template: " + name)
    if entry["hashes"] == "nix-update" and not re.fullmatch(
            r"(cacheOnlyPackages[.]x86_64-linux[.])?[a-z][a-z0-9-]+", entry.get("attr", "")):
        raise ValueError("nix-update entries need a flake package attribute: " + name)
    if "subpackage" in entry and (entry["hashes"] != "nix-update"
                                  or not re.fullmatch(r"[a-z][a-z0-9-]*", entry["subpackage"])):
        raise ValueError("Invalid subpackage: " + name)


def entry_for(name):
    entry = json.loads((ROOT / "ci/package-updates.json").read_text())["generic"][name]
    validate_entry(name, entry)
    return entry


def mask(entry, text):
    """Blank the fields a routine update may change; everything else must match."""
    for name, valid in FIELDS.items():
        text = re.sub(r'(?<![\w.-])' + name + r' = "' + valid + '";', name + ' = "<generated>";', text)
    if entry["hashes"] == "url":
        template = re.escape(entry["url"]).replace(re.escape("{version}"), VERSION)
        text = re.sub(r'url = "' + template + '";', 'url = "<generated>";', text)
    return text


def current_version(text):
    found = re.findall(r'(?<![\w.-])version = "(' + FIELDS["version"] + ')";', text)
    if not found:
        raise ValueError("No literal version to update")
    return found[0]


class GitHubOnly(HTTPRedirectHandler):
    """urllib forwards the Authorization header on redirects; never to another origin."""

    def redirect_request(self, request, fp, code, message, headers, url):
        target = urlsplit(url)
        if (target.scheme, target.netloc) != ("https", "api.github.com"):
            raise ValueError("Refusing a redirect away from https://api.github.com")
        return super().redirect_request(request, fp, code, message, headers, url)


def api(path):
    headers = {"User-Agent": "package-updater", "Accept": "application/vnd.github+json"}
    if os.environ.get("GH_TOKEN"):
        headers["Authorization"] = "Bearer " + os.environ["GH_TOKEN"]
    opener = build_opener(GitHubOnly())
    with opener.open(Request("https://api.github.com" + path, headers=headers), timeout=45) as response:
        return json.loads(response.read(8 * 1024 * 1024))


def natural(text):
    """Digit runs compare as numbers, so rc10 is above rc9 (plain SemVer would say below)."""
    return tuple((0, int(run)) if run.isdigit() else (1, run) for run in re.findall(r"\d+|[^\d]+", text))


def precedence(version):
    """SemVer ordering, extended to any number of numeric parts and to dates."""
    release, _, build = version.partition("+")
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", release):
        release = release.replace("-", ".")
    core = re.match(r"\d+(?:\.\d+)*", release)
    if not core:
        raise ValueError("Cannot order version " + version)
    parts = [int(part) for part in core[0].split(".")]
    while parts and parts[-1] == 0:
        parts.pop()
    rest = release[core.end():]
    # A "-" suffix is a prerelease and sorts below the release. A suffix without
    # one (1.2.3a) is a later patch of it.
    if rest.startswith("-"):
        stage = (0, tuple(natural(item) for item in re.split(r"[.-]", rest[1:])))
    else:
        stage = (1, natural(rest))
    return tuple(parts), stage, natural(build)


def discover(entry, current, fetch=None):
    fetch = fetch or api
    repo, prefix = entry["repo"], entry.get("prefix", "")
    if entry["track"] == "head":
        commit = fetch(f"/repos/{repo}/commits?per_page=1")[0]
        date = commit["commit"]["committer"]["date"][:10]
        match = re.fullmatch(r"(.*unstable-)(" + DATE + ")", current)
        if not match:
            raise ValueError("Branch tracking needs an ...unstable-<date> version")
        if "-" not in match[2]:
            date = date.replace("-", "")
        if date < match[2]:
            raise ValueError(f"Refusing to move {current} back to a commit of {date}")
        return {"version": match[1] + date, "rev": commit["sha"]}
    if entry.get("prereleases"):
        releases = fetch(f"/repos/{repo}/releases?per_page=30")
        tags = [item["tag_name"] for item in releases if not item["draft"]]
    else:
        tags = [fetch(f"/repos/{repo}/releases/latest")["tag_name"]]
    versions = [tag[len(prefix):] for tag in tags
                if tag.startswith(prefix) and re.fullmatch(VERSION, tag[len(prefix):])]
    if not versions:
        raise ValueError("No release tag matches the declared prefix")
    # The list is in creation order; a late patch of an old line must not win.
    version = max(versions, key=precedence)
    if precedence(version) < precedence(current):
        raise ValueError(f"Refusing to move {current} back to {version}")
    return {"version": version, "rev": None}


def without_hashes(text):
    return re.sub(r'(?<![\w.-])(hash|sha256|cargoHash|vendorHash|npmDepsHash) = "' + SRI + '";',
                  r'\1 = "<hash>";', text)


def verify(entry, old, new, fetch=None):
    """Publisher check: the new file must be exactly the declared upstream target.

    Version, commit, tag and asset URL are resolved again from upstream metadata
    and applied to the checked-out file. Nothing from the proposal is executed or
    evaluated. Source and dependency hashes are not checked here; check_hashes
    recomputes them in the PR's gate job.
    """
    fetch = fetch or api
    target = discover(entry, current_version(old), fetch)
    expected = edit(entry, old, target)
    if expected is None or without_hashes(new) != without_hashes(expected):
        raise ValueError("Proposal differs from the upstream target; upstream may have moved, retry next run")
    if entry["track"] == "head":
        before = re.findall(r'(?<![\w.-])rev = "(' + SHA + ')";', old)[0]
        status = fetch(f'/repos/{entry["repo"]}/compare/{before}...{target["rev"]}').get("status")
        if status != "ahead":
            raise ValueError("The new commit does not descend from the pinned one")


def validate_snapshot(value):
    if (set(value) != {"version", "rev"}
            or not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.+_-]*", value["version"])
            or (value["rev"] is not None and not re.fullmatch(SHA, value["rev"]))):
        raise ValueError("Invalid generic snapshot")
    return value


def replace_once(text, name, old, new):
    needle = f'{name} = "{old}";'
    if text.count(needle) != 1:
        raise ValueError(f"Expected one literal {name} pin")
    return text.replace(needle, f'{name} = "{new}";')


def edit(entry, text, snapshot):
    """Return the text with the new version; None when nothing moved."""
    current = current_version(text)
    prefix = entry.get("prefix", "")
    if entry["track"] == "head":
        revisions = re.findall(r'(?<![\w.-])rev = "(' + SHA + ')";', text)
        if len(revisions) != 1:
            raise ValueError("Expected one literal commit pin")
        if revisions[0] == snapshot["rev"]:
            return None
        text = replace_once(text, "rev", revisions[0], snapshot["rev"])
    elif current == snapshot["version"]:
        return None
    text = replace_once(text, "version", current, snapshot["version"])
    if entry["track"] == "release":
        for field in ["tag", "rev"]:
            if f'{field} = "{prefix}{current}";' in text:
                text = replace_once(text, field, prefix + current, prefix + snapshot["version"])
        if entry["hashes"] == "url":
            text = text.replace('url = "' + entry["url"].replace("{version}", current) + '";',
                                'url = "' + entry["url"].replace("{version}", snapshot["version"]) + '";')
    return text


def run(*args):
    return subprocess.run(args, cwd=ROOT, check=True, text=True, stdout=subprocess.PIPE, timeout=3000).stdout


def source_hash(entry, snapshot):
    if entry["hashes"] == "url":
        url = entry["url"].replace("{version}", snapshot["version"])
        return json.loads(run("nix", "store", "prefetch-file", "--json", url))["hash"]
    ref = snapshot["rev"] or entry.get("prefix", "") + snapshot["version"]
    return json.loads(run("nix", "flake", "prefetch", "--json", f'github:{entry["repo"]}/{ref}'))["hash"]


def nix_update(entry):
    command = ["nix-update", "--flake", entry["attr"], "--version=skip",
               "--override-filename", entry["file"]]
    # A nested dependency hash (a frontend's npmDeps) is only seen when named.
    if "subpackage" in entry:
        command += ["--subpackage", entry["subpackage"]]
    return command


def check_hashes(entry, hasher=source_hash):
    """Recompute the file's hashes from upstream and require them unchanged.

    A package build cannot show this: a stale source hash resolves to the cached
    contents of the previous version. nix-update also covers dependency hashes.
    """
    path = ROOT / entry["file"]
    text = path.read_text()
    if entry["hashes"] == "nix-update":
        try:
            subprocess.run(nix_update(entry), cwd=ROOT, check=True, stdout=sys.stderr, timeout=3000)
            if path.read_text() != text:
                raise ValueError("Committed hashes differ from upstream: " + entry["file"])
        finally:
            path.write_text(text)
        return
    revisions = re.findall(r'(?<![\w.-])rev = "(' + SHA + ')";', text)
    snapshot = {"version": current_version(text), "rev": revisions[0] if entry["track"] == "head" else None}
    hashes = re.findall(r'(?<![\w.-])(?:hash|sha256) = "(' + SRI + ')";', text)
    if len(hashes) != 1 or hasher(entry, snapshot) != hashes[0]:
        raise ValueError("Committed hash differs from upstream: " + entry["file"])


def apply(entry, snapshot, hasher=source_hash):
    path = ROOT / entry["file"]
    text = path.read_text()
    updated = edit(entry, text, snapshot)
    report = {"oldVersion": current_version(text), "newVersion": snapshot["version"],
              "changed": updated is not None}
    if updated is None:
        return report
    if entry["hashes"] == "nix-update":
        path.write_text(updated)
        # stdout is this handler's JSON report; keep nix-update's output on stderr.
        subprocess.run(nix_update(entry),
                       cwd=ROOT, check=True, stdout=sys.stderr, timeout=3000)
    else:
        hashes = re.findall(r'(?<![\w.-])(hash|sha256) = "(' + SRI + ')";', updated)
        if len(hashes) != 1:
            raise ValueError("Expected exactly one source hash")
        name, old = hashes[0]
        path.write_text(replace_once(updated, name, old, hasher(entry, snapshot)))
    if mask(entry, text) != mask(entry, path.read_text()):
        raise ValueError("Update changed more than the pin fields")
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--package", required=True)
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--write-snapshot", type=Path)
    group.add_argument("--snapshot", type=Path)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    entry = entry_for(args.package)
    if args.write_snapshot:
        current = current_version((ROOT / entry["file"]).read_text())
        args.write_snapshot.write_text(json.dumps(discover(entry, current)) + "\n")
        return
    snapshot = validate_snapshot(json.loads(args.snapshot.read_text()))
    if args.apply:
        print(json.dumps({"package": args.package, **apply(entry, snapshot)}))


if __name__ == "__main__":
    main()
