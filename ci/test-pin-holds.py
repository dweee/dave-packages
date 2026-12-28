#!/usr/bin/env python3
"""The pin declarations stay complete, and the monitor fails for unowned stale pins."""
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys
import unittest

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("monitor", ROOT / "ci/update-monitor.py")
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def report(updates=(), manual=()):
    return {"updates": list(updates), "manualReview": list(manual), "errors": []}


class PinHolds(unittest.TestCase):
    def test_declarations_name_things_that_exist(self):
        inputs = json.loads((ROOT / "ci/tracking-inputs.json").read_text())["inputs"]
        for item in m.declarations():
            if "input" in item:
                self.assertIn(item["input"], inputs)
            else:
                self.assertTrue((ROOT / item["file"]).exists(), item["file"])

    def test_every_revision_pinned_input_has_a_reason(self):
        inputs = json.loads((ROOT / "ci/tracking-inputs.json").read_text())["inputs"]
        value = m.classify(report(), m.declarations(), {}, inputs)
        self.assertEqual(value["undeclaredInputs"], [])

    def test_stale_pins_are_separated_and_fail(self):
        items = [{"kind": "held", "file": "pkgs/held/", "reason": "r"},
                 {"kind": "unwatched", "file": "pkgs/opaque.nix", "reason": "r"}]
        updates = [{"repository": "o/held", "latest": "2", "pins": [{"file": "pkgs/held/a.nix", "pin": "1"}]},
                   {"repository": "o/auto", "latest": "2", "pins": [{"file": "pkgs/auto.nix", "pin": "1"}]},
                   {"repository": "o/other", "latest": "2", "pins": [{"file": "pkgs/opaque.nix", "pin": "1"}]}]
        value = m.classify(report(updates, ["pkgs/opaque.nix", "pkgs/new.nix"]), items,
                           {"pkgs/auto.nix": "o/auto"}, {})
        self.assertEqual([entry["file"] for entry in value["held"]], ["pkgs/held/a.nix"])
        self.assertEqual([entry["file"] for entry in value["updating"]], ["pkgs/auto.nix"])
        self.assertEqual([entry["file"] for entry in value["stale"]], ["pkgs/opaque.nix"])
        self.assertEqual(value["unclassified"], ["pkgs/new.nix"])
        self.assertEqual(m.failures(value), ["stale", "unclassified"])

    def test_a_handler_owns_only_the_repository_it_follows(self):
        updates = [{"repository": "o/dependency", "latest": "2", "pins": [{"file": "pkgs/a.nix", "pin": "1"}]}]
        value = m.classify(report(updates), [], {"pkgs/a.nix": "o/main"}, {})
        self.assertEqual(len(value["stale"]), 1)

    def test_a_readable_neighbour_does_not_hide_an_unreadable_fetcher(self):
        text = ('''{ fetchFromGitHub, fetchurl }: {
  inherit (x) name; version = "1.0";
  src = fetchFromGitHub { owner = "o"; repo = "main"; tag = "v${version}"; hash = "x"; };
  extra = fetchFromGitHub {
    owner = "o";
    repo = "second";
    rev = finalAttrs.version;
    hash = "y";
  };
  passthru = { inherit fetchurl fetchFromGitHub; };
}''')
        found = m.unreadable(text)
        self.assertEqual([(entry["fetcher"], entry["line"]) for entry in found], [("fetchFromGitHub", 4)])
        state = {"updates": [], "errors": [], "manualReview": ["pkgs/a.nix"],
                 "unreadable": [{"file": "pkgs/a.nix", **entry} for entry in found],
                 "readPins": [("pkgs/a.nix", "o/main")]}
        # The generic handler reads and owns the first pin only.
        value = m.classify(state, [], {"pkgs/a.nix": "o/main"}, {})
        self.assertEqual(value["unclassified"], ["pkgs/a.nix"])
        self.assertEqual(len(value["unreadable"]), 1)

    def test_a_declaration_covers_only_the_fetchers_it_counts(self):
        entries = [{"file": "pkgs/a.nix", "fetcher": "fetchurl", "line": line} for line in (1, 2)]
        for items, expected in [([{"kind": "unwatched", "file": "pkgs/a.nix", "reason": "r"}], ["pkgs/a.nix"]),
                                ([{"kind": "unwatched", "file": "pkgs/a.nix", "reason": "r", "unreadable": 2}], []),
                                ([{"kind": "unwatched", "file": "pkgs/", "reason": "r"}], [])]:
            state = {"updates": [], "errors": [], "manualReview": ["pkgs/a.nix"], "unreadable": list(entries)}
            self.assertEqual(m.classify(state, items, {}, {})["unclassified"], expected)

    def test_the_tree_has_no_unexplained_fetcher(self):
        state = {"updates": [], "errors": [], "manualReview": [], "unreadable": [], "readPins": []}
        for name in subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0"):
            if not name.endswith((".nix", ".json", ".toml", ".yaml", ".yml")) or name.startswith(("ci/", "docs/")) \
                    or name.endswith(("flake.lock", "package-lock.json", "pnpm-lock.yaml")):
                continue
            text = (ROOT / name).read_text(errors="replace")
            for repo, ref in m.discover(text):
                if re.fullmatch(r"[\w.+-]+", ref):
                    state["readPins"].append((name, repo))
                else:
                    state["manualReview"].append(name)
            for entry in m.unreadable(text):
                state["unreadable"].append({"file": name, **entry})
                state["manualReview"].append(name)
        self.assertEqual(m.classify(state, m.declarations(), m.handler_files(), {})["unclassified"], [])

    def test_interpolated_final_attrs_tags_are_read(self):
        text = 'version = "1.2";\nsrc = fetchFromGitHub {\n owner = "a";\n repo = "b";\n tag = "v${finalAttrs.version}";\n hash = "x";\n};'
        self.assertEqual(m.discover(text), [("a/b", "v1.2")])


if __name__ == "__main__":
    unittest.main()
