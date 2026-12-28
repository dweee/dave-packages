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
        items = [{"kind": "held", "file": "pkgs/held/", "reason": "r", "pins": 1},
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
                                ([{"kind": "unwatched", "file": "pkgs/", "reason": "r", "pins": 2}], []),
                                ([{"kind": "unwatched", "file": "pkgs/", "reason": "r", "pins": 1}], ["pkgs/"])]:
            state = {"updates": [], "errors": [], "manualReview": ["pkgs/a.nix"], "unreadable": list(entries)}
            self.assertEqual(m.classify(state, items, {}, {})["unclassified"], expected)

    def test_a_wrapper_pin_is_read_and_needs_an_owner(self):
        text = ('''mkGithubComponent {
  owner = "o";
  repo = "component";
  domain = "c";
  version = "2.2.2";
  hash = "x";
}
{ src = fetchFromGitHub { owner = "o"; repo = "lib"; rev = "v1"; hash = "y"; }; }''')
        self.assertEqual(m.wrapped(text), [{"fetcher": "wrapper", "line": 2, "repo": "o/component", "ref": "v2.2.2"}])
        entry = {"file": "pkgs/a.nix", "fetcher": "wrapper", "line": 2, "repo": "o/component"}

        def state():
            return {"updates": [], "errors": [], "manualReview": ["pkgs/a.nix"], "unreadable": [dict(entry)],
                    "readPins": [("pkgs/a.nix", "o/component", "v2.2.2")]}
        self.assertEqual(m.classify(state(), [], {}, {})["unclassified"], ["pkgs/a.nix"])
        self.assertEqual(m.classify(state(), [], {"pkgs/a.nix": "o/component"}, {})["unclassified"], [])
        self.assertEqual(m.classify(state(), [], {"pkgs/a.nix": "o/other"}, {})["unclassified"], ["pkgs/a.nix"])

    def test_a_new_pin_beneath_a_directory_declaration_shows_up(self):
        items = [{"kind": "held", "file": "pkgs/d/", "reason": "r", "pins": 1}]
        pins = [("pkgs/d/a.nix", "o/a", "v1"), ("pkgs/d/b.nix", "o/a", "v1")]
        for extra, expected in [([], []), ([("pkgs/d/c.nix", "o/new", "v1")], ["pkgs/d/"])]:
            value = m.classify({"updates": [], "errors": [], "manualReview": [], "unreadable": [],
                                "readPins": pins + extra}, items, {}, {})
            self.assertEqual(value["unclassified"], expected)

    def test_raw_file_pins_count_for_their_directory(self):
        url = "https://raw.githubusercontent.com/o/r/abc/a.yaml"
        items = [{"kind": "held", "file": "pkgs/d/", "reason": "r", "pins": 0}]
        findings, manual, raw, opaque = {}, [], [], []
        m.collect("pkgs/d/a.nix", f'url = "{url}";\n hash = "sha256-old=";', findings, manual, raw, opaque)
        state = {"updates": [], "errors": [], "manualReview": manual, "unreadable": opaque,
                 "readPins": m.read_pins(findings, raw)}
        self.assertEqual(m.classify(state, items, {}, {})["unclassified"], ["pkgs/d/"])

    def test_directory_declarations_count_exactly(self):
        state = self.tree()
        for item in m.declarations():
            if item.get("file", "").endswith("/"):
                with self.subTest(item["file"]):
                    self.assertEqual(m.directory_pins(state, m.handler_files(), item["file"]), item["pins"])

    def tree(self):
        """The pins of the checked-out tree, read as the monitor reads them."""
        findings, manual, raw, opaque = {}, [], [], []
        for name in subprocess.check_output(["git", "ls-files", "-z"], cwd=ROOT).decode().split("\0"):
            if not name.endswith((".nix", ".json", ".toml", ".yaml", ".yml")) or name.startswith(("ci/", "docs/")) \
                    or name.endswith(("flake.lock", "package-lock.json", "pnpm-lock.yaml")):
                continue
            m.collect(name, (ROOT / name).read_text(errors="replace"), findings, manual, raw, opaque)
        return {"updates": [], "errors": [], "manualReview": manual, "unreadable": opaque,
                "readPins": m.read_pins(findings, raw)}

    def test_the_tree_has_no_unexplained_fetcher(self):
        state = self.tree()
        self.assertEqual(m.classify(state, m.declarations(), m.handler_files(), {})["unclassified"], [])

    def test_interpolated_final_attrs_tags_are_read(self):
        text = 'version = "1.2";\nsrc = fetchFromGitHub {\n owner = "a";\n repo = "b";\n tag = "v${finalAttrs.version}";\n hash = "x";\n};'
        self.assertEqual(m.discover(text), [("a/b", "v1.2")])


if __name__ == "__main__":
    unittest.main()
