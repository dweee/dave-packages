#!/usr/bin/env python3
import base64
import copy
import importlib.util
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('horizon_update', ROOT / 'pkgs/horizon/update.py')
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)
pubspec = importlib.util.spec_from_file_location('horizon_publisher', ROOT / 'ci/package-updates.py')
pub = importlib.util.module_from_spec(pubspec)
pubspec.loader.exec_module(pub)
HASH = 'sha256-' + 'A' * 43 + '='


class Horizon(unittest.TestCase):
    def fixtures(self):
        listed = {
            'format': 2, 'role': 'releases', 'bases': ['https://dl.playhorizon.dev/{tag}/{file}'],
            'tags': [
                {'tag': 'launcher@1.2.3', 'files': []},
                {'tag': 'launcher@1.2.10', 'files': []},
                {'tag': 'nightly-2026-11-07-bbbbbbb', 'files': []},
                {'tag': 'sdk-' + 'c' * 40, 'files': []},
                {'tag': 'nightly-2026-11-08-ccccccc', 'files': []},
                {'tag': 'nightly-2026-11-08-0000000', 'files': []},
            ],
            'objects': {
                'horizon@' + 'b' * 40: {'sha256': '11' * 32},
                'horizon@' + 'c' * 40: {'sha256': '22' * 32},
                'horizon-mixins@' + 'e' * 40: {'sha256': '33' * 32},
            },
        }
        def commit(repo, ref):
            return ('e' * 40 if repo == u.MIXINS else 'a' * 40 if ref.startswith('launcher@') else 'd' * 40, '2026-11-12')
        return listed, commit

    def test_real_resolver_apply_all_channels_then_frozen_noop(self):
        listed, commit = self.fixtures()
        with patch.object(u, 'releases', return_value=listed), patch.object(u, 'commit', side_effect=commit), \
             patch.object(u, 'mixins_rev', return_value='e' * 40) as mixins, \
             patch.object(u, 'source_hash', return_value=HASH) as source, patch.object(u, 'cargo_hash', return_value=HASH) as cargo:
            new, changes = u.resolve({}, ['stable', 'unstable', 'head'], 'x86_64-linux', False)
            self.assertTrue(changes)
            # The newest date wins; on a tie, the first listed.
            for channel in ('stable', 'unstable'):
                pin = new['game'][channel]
                self.assertEqual(pin['rev'], 'c' * 40)
                self.assertEqual(pin['url'], 'https://dl.playhorizon.dev/objects/' + '22' * 32)
                self.assertEqual(pin['hash'], u.sri('22' * 32))
                self.assertEqual(pin['release'], 'nightly-2026-11-08')
                self.assertEqual(pin['nightly'], '2026-11-08 ccccccc')
                self.assertEqual(new['bin'][channel]['tag'], 'nightly-2026-11-08-ccccccc')
            self.assertEqual(new['game']['head']['rev'], 'd' * 40)
            self.assertNotIn('url', new['game']['head'])
            self.assertEqual(new['launcher']['stable']['rev'], 'a' * 40)
            self.assertEqual(new['launcher']['stable']['version'], '1.2.10')
            self.assertEqual(new['mixins']['rev'], 'e' * 40)
            # Only GitHub's commits are prefetched: the Nightly archive's digest comes from the list.
            self.assertEqual({call.args[1] for call in source.call_args_list}, {'a' * 40, 'd' * 40, 'e' * 40})
            cargo.reset_mock()
            again, changes = u.resolve(new, ['stable', 'unstable', 'head'], 'x86_64-linux', False)
            self.assertEqual(again, new)
            self.assertEqual(changes, [])
            cargo.assert_not_called()
            self.assertEqual(mixins.call_args.args, ('a' * 40,))

    def test_a_github_pinned_nightly_moves_to_the_list_archive(self):
        listed, commit = self.fixtures()
        old = {'game': {'stable': {'rev': 'c' * 40, 'hash': HASH, 'cargoHash': HASH, 'version': 'x'}}}
        with patch.object(u, 'releases', return_value=listed), patch.object(u, 'commit', side_effect=commit), \
             patch.object(u, 'mixins_rev', return_value='e' * 40), \
             patch.object(u, 'source_hash', return_value=HASH), patch.object(u, 'cargo_hash', return_value=HASH) as cargo:
            new, changes = u.resolve(old, ['stable'], 'x86_64-linux', False)
        self.assertIn('url', new['game']['stable'])
        self.assertTrue(any(c.startswith('game stable') for c in changes))
        cargo.assert_called()

    def test_check_uses_selected_new_launcher_for_mixins(self):
        listed, commit = self.fixtures()
        old = {'launcher': {'stable': {'rev': 'f' * 40}}}
        with patch.object(u, 'releases', return_value=listed), patch.object(u, 'commit', side_effect=commit), \
             patch.object(u, 'mixins_rev', return_value='e' * 40) as mixins, \
             patch.object(u, 'source_hash', side_effect=AssertionError('check must not hash')):
            u.resolve(old, ['stable'], 'x86_64-linux', True)
            mixins.assert_called_once_with('a' * 40)
            self.assertEqual(old['launcher']['stable']['rev'], 'f' * 40)

    def test_releases_list_is_decoded_and_checked(self):
        payload = {'format': 2, 'role': 'releases', 'bases': ['https://dl.playhorizon.dev/{tag}/{file}'], 'tags': []}
        envelope = lambda p: {'payload': base64.b64encode(json.dumps(p).encode()).decode(), 'signatures': []}
        with patch.object(u, 'fetch', return_value=envelope(payload)) as fetch:
            self.assertEqual(u.releases(), payload)
        self.assertEqual(fetch.call_args.args[0], 'https://dl.playhorizon.dev/dist/releases.json')
        for bad in [{**payload, 'role': 'registry'}, {**payload, 'format': 1},
                    {**payload, 'bases': ['https://example.invalid/{tag}/{file}']}]:
            with self.subTest(bad=bad), patch.object(u, 'fetch', return_value=envelope(bad)):
                with self.assertRaises(ValueError):
                    u.releases()

    def test_fill_matches_upstream_encoding(self):
        self.assertEqual(u.fill(u.DIST, 'launcher@0.2.109', 'horizon-launcher-macos-arm64.zip'),
                         'https://dl.playhorizon.dev/launcher@0.2.109/horizon-launcher-macos-arm64.zip')
        self.assertEqual(u.fill(u.DIST, 'a/b', 'c d'), 'https://dl.playhorizon.dev/a%2Fb/c%20d')

    def test_snapshot_replay_never_falls_back_to_network(self):
        url = 'https://api.github.com/repos/' + u.REPO + '/commits/main'
        with patch.object(u, 'REPLAY', {url: base64.b64encode(b'{"sha":"frozen"}').decode()}), \
             patch.object(u.urllib.request, 'urlopen', side_effect=AssertionError('network forbidden')):
            self.assertEqual(u.fetch(url), {'sha': 'frozen'})
            with self.assertRaises(ValueError):
                u.fetch(url + '-missing')

    def test_cargo_hash_uses_git_filtered_source(self):
        mismatch = subprocess.CompletedProcess([], 1, '', 'got: ' + HASH)
        with patch.object(u, 'nix', return_value=mismatch) as nix:
            self.assertEqual(u.cargo_hash('game', {'rev': 'a' * 40}, 'x86_64-linux'), HASH)
        expression = nix.call_args.args[-1]
        self.assertIn('git+file://', expression)
        self.assertNotIn('getFlake "path:', expression)

    def test_mixins_literal_and_shared_pin_use_the_selected_commit(self):
        revision = 'a' * 40
        pin = 'b' * 40
        root = f'https://raw.githubusercontent.com/{u.REPO}/{revision}/'
        with patch.object(u, 'fetch', return_value=f'const MIXINS_REV: &str = "{pin}";'.encode()):
            self.assertEqual(u.mixins_rev(revision), pin)
        delegated = b'pub const MIXINS_REV: &str = horizon_platform::mod_package::mixins_tool::REV;'
        with patch.object(u, 'fetch', side_effect=[delegated, f'pub const REV: &str = "{pin}";'.encode()]) as fetch:
            self.assertEqual(u.mixins_rev(revision), pin)
            self.assertEqual(fetch.call_args_list[-1].args[0], root + 'crates/horizon-mod-package/src/mixins_tool.rs')
        for responses in [[b'unknown declaration'], [delegated, b'pub const REV: &str = "main";']]:
            with self.subTest(responses=responses), patch.object(u, 'fetch', side_effect=responses):
                with self.assertRaisesRegex(ValueError, 'Unsupported Horizon mixins'):
                    u.mixins_rev(revision)

    def test_binary_assets_keep_only_published_supported_pairs(self):
        listed, _ = self.fixtures()
        tag = {'tag': 'nightly-2026-11-07-bbbbbbb', 'files': [{'name': 'horizon-linux-x86_64.tar.gz', 'sha256': '00' * 32}]}
        pins = u.asset_pins(listed, tag, u.GAME_ASSETS)
        self.assertEqual(set(pins), {'x86_64-linux'})
        self.assertEqual(pins['x86_64-linux']['url'],
                         'https://dl.playhorizon.dev/nightly-2026-11-07-bbbbbbb/horizon-linux-x86_64.tar.gz')
        self.assertNotIn('aarch64-linux', pins)

    def test_a_platform_missing_from_the_newest_nightly_uses_the_newest_that_has_it(self):
        listed, _ = self.fixtures()
        linux = {'name': 'horizon-linux-x86_64.tar.gz', 'sha256': '01' * 32}
        mac = {'name': 'horizon-macos-arm64.zip', 'sha256': '02' * 32}
        listed['tags'][2]['files'] = [linux, mac]
        listed['tags'][4]['files'] = [linux]
        pins = u.nightly_assets(listed, u.GAME_ASSETS)
        self.assertNotIn('version', pins['x86_64-linux'])
        self.assertIn('nightly-2026-11-08-ccccccc', pins['x86_64-linux']['url'])
        self.assertEqual(pins['aarch64-darwin']['version'], '0-unstable-2026-11-07')
        self.assertIn('nightly-2026-11-07-bbbbbbb', pins['aarch64-darwin']['url'])
        self.assertNotIn('x86_64-darwin', pins)

    def test_publisher_accepts_data_and_rejects_injected_sources(self):
        content = json.loads((ROOT / 'pkgs/horizon/sources.json').read_text())
        self.assertEqual(pub.normalized('pkgs/horizon/sources.json', json.dumps(content).encode()), '<generated Horizon pins>')
        for change in ['unexpected', 'private-url', 'old-github-url', 'private-source', 'head-archive', 'unsupported-platform']:
            bad = copy.deepcopy(content)
            if change == 'unexpected': bad['script'] = 'executable'
            elif change == 'private-url': bad['bin']['stable']['game']['x86_64-linux']['url'] = 'https://git.monke.fail/private'
            elif change == 'old-github-url':
                bad['bin']['stable']['game']['x86_64-linux']['url'] = 'https://github.com/horizon-rust/horizon/releases/download/nightly/horizon-linux-x86_64.tar.gz'
            elif change == 'private-source': bad['game']['stable']['url'] = 'https://git.monke.fail/private.tar.gz'
            elif change == 'head-archive': bad['game']['head']['url'] = bad['game']['stable']['url']
            else: bad['bin']['stable']['game']['aarch64-linux'] = bad['bin']['stable']['game']['x86_64-linux']
            with self.subTest(change=change), self.assertRaises(ValueError):
                pub.normalized('pkgs/horizon/sources.json', json.dumps(bad).encode())

    def test_workflows_reuse_guarded_publisher_without_legacy_closures(self):
        caller = (ROOT / '.github/workflows/horizon-updates.yml').read_text()
        workflow = (ROOT / '.github/workflows/package-updates.yml').read_text()
        self.assertIn('uses: ./.github/workflows/package-updates.yml', caller)
        self.assertNotIn('gh pr close', caller)
        self.assertNotIn('automation/horizon-', caller)
        self.assertIn('workflow_call:', workflow)
        self.assertIn('ci/package-updates.py publish', workflow)
        # The gate runs inside the Horizon handler's own failure boundary.
        commands = [' '.join(command) for command in pub.gate_commands('horizon')]
        for system in ('x86_64-linux', 'aarch64-linux', 'aarch64-darwin'):
            self.assertTrue(any(f'.#legacyPackages.{system}.horizonPackages.packages' in c for c in commands))
        self.assertTrue(any('ci/public-closure.py' in c and 'horizon' in c for c in commands))


if __name__ == '__main__': unittest.main()
