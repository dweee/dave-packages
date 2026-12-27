#!/usr/bin/env python3
"""The pin declarations stay complete, and the monitor fails for unowned stale pins."""
import importlib.util
import json
from pathlib import Path
import re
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

    def test_interpolated_final_attrs_tags_are_read(self):
        text = 'version = "1.2";\nsrc = fetchFromGitHub {\n owner = "a";\n repo = "b";\n tag = "v${finalAttrs.version}";\n hash = "x";\n};'
        self.assertEqual(m.discover(text), [("a/b", "v1.2")])


if __name__ == "__main__":
    unittest.main()
