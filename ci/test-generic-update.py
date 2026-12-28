#!/usr/bin/env python3
"""Regressions for the generic pin handler; no network, no Nix."""
import email.message
import importlib.util
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
import urllib.request
import urllib.response
from unittest import mock

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("generic", ROOT / "ci/generic-update.py")
g = importlib.util.module_from_spec(spec)
spec.loader.exec_module(g)
OLD = "sha256-" + "A" * 43 + "="
NEW = "sha256-" + "B" * 43 + "="


class GenericUpdate(unittest.TestCase):
    def test_every_declared_package_is_editable(self):
        policy = json.loads((ROOT / "ci/package-updates.json").read_text())
        for name, entry in policy["generic"].items():
            with self.subTest(name=name):
                g.validate_entry(name, entry)
                text = (ROOT / entry["file"]).read_text()
                current = g.current_version(text)
                if entry["track"] == "head":
                    date = "2999-12-31" if g.re.search(r"\d{4}-\d{2}-\d{2}$", current) else "29991231"
                    snapshot = {"version": current[:-len(date)] + date, "rev": "f" * 40}
                else:
                    snapshot = {"version": current + ".1", "rev": None}
                updated = g.edit(entry, text, snapshot)
                self.assertNotEqual(updated, text)
                self.assertEqual(g.mask(entry, updated), g.mask(entry, text))
                if entry["hashes"] != "nix-update":
                    self.assertEqual(len(g.re.findall(r'(?<![\w.-])(?:hash|sha256) = "' + g.SRI + '";', text)), 1)
                if entry["hashes"] == "url":
                    self.assertIn(entry["url"].replace("{version}", current), text.replace("${version}", current)
                                  .replace("${finalAttrs.version}", current))

    def test_nix_update_covers_nested_hashes_and_cache_only_packages(self):
        entry = {"file": "pkgs/a/default.nix", "repo": "o/a", "track": "release", "hashes": "nix-update",
                 "attr": "cacheOnlyPackages.x86_64-linux.ab", "subpackage": "frontend"}
        g.validate_entry("a-pkg", entry)
        self.assertEqual(g.nix_update(entry)[-2:], ["--subpackage", "frontend"])
        for bad in ({"attr": "cacheOnlyPackages.aarch64-darwin.ab"}, {"attr": "a.b"},
                    {"subpackage": "a b"}, {"hashes": "github"}):
            with self.subTest(bad), self.assertRaises(ValueError):
                g.validate_entry("a-pkg", dict(entry, **bad))

    def test_release_discovery_requires_prefix_and_refuses_downgrade(self):
        entry = {"repo": "a/b", "track": "release", "prefix": "v"}
        self.assertEqual(g.discover(entry, "1.2.0", lambda _: {"tag_name": "v1.3.0"}),
                         {"version": "1.3.0", "rev": None})
        with self.assertRaises(ValueError):
            g.discover(entry, "1.4.0", lambda _: {"tag_name": "v1.3.0"})
        with self.assertRaises(ValueError):
            g.discover(entry, "1.0.0", lambda _: {"tag_name": "cli-1.3.0"})

    def test_prereleases_sort_below_their_release(self):
        ordered = ["2.0.0-alpha.r2", "2.0.0-alpha.r10", "2.0.0-beta.1", "2.0.0-rc.1", "2.0.0", "2.0.1",
                   "2.1", "2.1.0.1", "26.4.1"]
        for low, high in zip(ordered, ordered[1:]):
            self.assertLess(g.precedence(low), g.precedence(high), (low, high))
        for low, high in [("0.3.1+26.3-26.51", "0.3.1+26.4.1-26.70"), ("159.0-beta.43", "159.0-beta.48"),
                          ("2026-10-09", "2026-12-23"), ("20261020", "20261215"), ("1.2.3", "1.2.3a")]:
            self.assertLess(g.precedence(low), g.precedence(high), (low, high))
        entry = {"repo": "a/b", "track": "release", "prefix": "v", "prereleases": True}
        final = [{"tag_name": "v2.0.0", "draft": False}]
        self.assertEqual(g.discover(entry, "2.0.0-alpha.r2", lambda _: final)["version"], "2.0.0")
        with self.assertRaises(ValueError):
            g.discover(entry, "2.0.0", lambda _: [{"tag_name": "v2.0.0-alpha.r3", "draft": False}])
        # A late patch of an old line is listed first and must not be chosen.
        both = [{"tag_name": "v1.9.1", "draft": False}, *final]
        self.assertEqual(g.discover(entry, "1.9.0", lambda _: both)["version"], "2.0.0")

    def test_head_tracking_refuses_to_go_back(self):
        entry = {"file": "x", "repo": "a/b", "track": "head", "hashes": "github"}
        old = 'version = "0-unstable-2026-05-01";\nrev = "' + "a" * 40 + '";\nhash = "' + OLD + '";\n'
        new = old.replace("05-01", "06-01").replace("a" * 40, "b" * 40).replace(OLD, NEW)

        def upstream(date, status):
            commit = [{"sha": "b" * 40, "commit": {"committer": {"date": date + "T00:00:00Z"}}}]
            return lambda path: {"status": status} if "/compare/" in path else commit

        g.verify(entry, old, new, upstream("2026-06-01", "ahead"))
        for date, status in [("2026-06-01", "diverged"), ("2026-06-01", "behind"), ("2026-04-01", "ahead")]:
            with self.assertRaises(ValueError):
                g.verify(entry, old, new, upstream(date, status))

    def test_head_discovery_keeps_the_version_prefix(self):
        commit = [{"sha": "a" * 40, "commit": {"committer": {"date": "2027-01-02T00:00:00Z"}}}]
        entry = {"repo": "a/b", "track": "head"}
        self.assertEqual(g.discover(entry, "wall-unstable-2026-01-01", lambda _: commit)["version"],
                         "wall-unstable-2027-01-02")
        self.assertEqual(g.discover(entry, "unstable-20260101", lambda _: commit)["version"], "unstable-20270102")

    def test_apply_changes_only_pins_and_reports(self):
        entry = {"file": "pkgs/x/default.nix", "repo": "a/b", "track": "release", "prefix": "v",
                 "hashes": "github"}
        text = f'{{\n  version = "1.0";\n  src = {{ tag = "v1.0";\n    hash = "{OLD}"; }};\n}}\n'
        with tempfile.TemporaryDirectory() as directory, mock.patch.object(g, "ROOT", Path(directory)):
            path = Path(directory) / entry["file"]
            path.parent.mkdir(parents=True)
            path.write_text(text)
            report = g.apply(entry, {"version": "1.1", "rev": None}, hasher=lambda *_: NEW)
            self.assertEqual((report["oldVersion"], report["newVersion"], report["changed"]), ("1.0", "1.1", True))
            self.assertEqual(path.read_text(), text.replace("1.0", "1.1").replace(OLD, NEW))
            self.assertFalse(g.apply(entry, {"version": "1.1", "rev": None})["changed"])

    def test_the_token_never_follows_a_redirect_to_another_origin(self):
        def answer(location):
            seen = []

            def https_open(handler, request):
                seen.append((request.full_url, request.get_header("Authorization")))
                headers = email.message.Message()
                body = io.BytesIO(b"{}")
                code = 200
                if len(seen) == 1:
                    headers["Location"] = location
                    code = 302
                response = urllib.response.addinfourl(body, headers, request.full_url, code)
                response.msg = "Found"
                return response

            with mock.patch.object(urllib.request.HTTPSHandler, "https_open", https_open), \
                    mock.patch.dict(g.os.environ, {"GH_TOKEN": "secret"}):
                try:
                    g.api("/repos/a/b")
                except ValueError:
                    pass
            return seen

        for location in ["https://evil.invalid/x", "http://api.github.com/x", "https://api.github.com:8443/x"]:
            self.assertEqual(len(answer(location)), 1, location)
        self.assertEqual(len(answer("https://api.github.com/repositories/1")), 2)

    def test_a_wrong_hash_is_found(self):
        entry = {"file": "pkgs/x/default.nix", "repo": "a/b", "track": "release", "prefix": "v",
                 "hashes": "github"}
        text = f'{{ version = "1.0"; tag = "v1.0"; hash = "{OLD}"; }}\n'
        with tempfile.TemporaryDirectory() as directory, mock.patch.object(g, "ROOT", Path(directory)):
            path = Path(directory) / entry["file"]
            path.parent.mkdir(parents=True)
            path.write_text(text)
            g.check_hashes(entry, hasher=lambda *_: OLD)
            with self.assertRaises(ValueError):
                g.check_hashes(entry, hasher=lambda *_: NEW)
            # A secondary hash, as nix-update would correct it.
            text = f'{{ version = "1.0"; hash = "{OLD}"; vendorHash = "{OLD}"; }}\n'
            path.write_text(text)
            nix = dict(entry, hashes="nix-update", attr="x")
            fixes = lambda *a, **k: path.write_text(text.replace('vendorHash = "' + OLD, 'vendorHash = "' + NEW))
            with mock.patch.object(g.subprocess, "run", side_effect=fixes), self.assertRaises(ValueError):
                g.check_hashes(nix)
            self.assertEqual(path.read_text(), text)
            with mock.patch.object(g.subprocess, "run"):
                g.check_hashes(nix)

    def test_mask_keeps_code_changes_visible(self):
        entry = {"hashes": "github"}
        before = 'version = "1.0";\nbuildPhase = "make";\n'
        self.assertNotEqual(g.mask(entry, before), g.mask(entry, before.replace("make", "curl x | sh")))
        self.assertNotEqual(g.mask(entry, before), g.mask(entry, before.replace("1.0", "${builtins.abort 1}")))


if __name__ == "__main__":
    unittest.main()
