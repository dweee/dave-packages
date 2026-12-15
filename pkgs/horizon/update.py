#!/usr/bin/env python3
"""Pin Horizon's three channels in sources.json.

  stable    the game: the newest Nightly in Horizon's signed releases list; the launcher: its newest launcher@X.Y.Z
  unstable  the game: as stable (the list has no rolling `nightly` tag); the launcher: as stable
  head      both: main's newest commit on GitHub

Nightlies and the launcher's prebuilt archives come from the signed releases list upstream's
launchers and servers read (https://dl.playhorizon.dev/dist/releases.json, crates/horizon-addresses
DIST_BASES): it pins every offered tag's files and every Nightly's source archive by SHA-256.
Nightly source builds fetch that archive by its digest from the list's `objects`, which upstream
keeps for native-mod builds; the launcher and head builds fetch the commit from GitHub. A tag's
files stay fetchable only while the list offers it, so the -bin pins need this to keep running.

  update.py [--check] [--channel stable|unstable|head ...] [--system SYSTEM]

--check changes nothing and prints `update available <what>: <current> -> <latest>` lines
(ci/update-monitor.py collects those). Needs nix, and GH_TOKEN or GITHUB_TOKEN to avoid rate limits.
"""
import argparse
import base64
import datetime as dt
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SOURCES = HERE / 'sources.json'
REPO = 'horizon-rust/horizon'
MIXINS = 'horizon-rust/horizon-mixins'
REPLAY = None
CAPTURE = None
FAKE = 'sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='
DIST = 'https://dl.playhorizon.dev/{tag}/{file}'
LAUNCHER_TAG = re.compile(r'^launcher@(\d+)\.(\d+)\.(\d+)$')
NIGHTLY = re.compile(r'^nightly-(\d{4}-\d{2}-\d{2})-([0-9a-f]{7,40})$')
SOURCE_ARCHIVE = 'horizon-source.tar.gz'
LAUNCHER_ASSETS = {
    'x86_64-linux': 'horizon-launcher-linux-x86_64.tar.gz',
    'aarch64-darwin': 'horizon-launcher-macos-arm64.zip',
    'x86_64-darwin': 'horizon-launcher-macos-x64.zip',
}
GAME_ASSETS = {
    'x86_64-linux': 'horizon-linux-x86_64.tar.gz',
    'aarch64-darwin': 'horizon-macos-arm64.zip',
    'x86_64-darwin': 'horizon-macos-x64.zip',
}
SERVER_ASSETS = {
    'x86_64-linux': 'horizon-server-linux-x86_64.tar.gz',
    # The macOS game folders hold horizon-server beside the full game.
    'aarch64-darwin': 'horizon-macos-arm64.zip',
    'x86_64-darwin': 'horizon-macos-x64.zip',
}


def fetch(url, raw=False):
    if REPLAY is not None:
        if url not in REPLAY:
            raise ValueError('Frozen Horizon snapshot lacks ' + url)
        data = base64.b64decode(REPLAY[url], validate=True)
        return data if raw else json.loads(data)
    request = urllib.request.Request(url, headers={'User-Agent': 'dave-packages-horizon-update'})
    token = os.environ.get('GH_TOKEN') or os.environ.get('GITHUB_TOKEN')
    if token and url.startswith('https://api.github.com/'):
        request.add_header('Authorization', 'Bearer ' + token)
    with urllib.request.urlopen(request, timeout=60) as response:
        data = response.read()
    if CAPTURE is not None:
        CAPTURE[url] = base64.b64encode(data).decode()
    return data if raw else json.loads(data)


def api(path):
    return fetch('https://api.github.com/repos/' + path)


def fill(base, tag, file):
    """crates/horizon-release-sign dist::fill: each part percent-encoded, '@' and '+' kept."""
    def component(text):
        return ''.join(c if re.fullmatch(r'[A-Za-z0-9._@+-]', c) else f'%{ord(c):02X}' for c in text)
    return base.replace('{tag}', component(tag)).replace('{file}', component(file))


def releases():
    """The payload of the signed releases list (format 2). Its signatures are upstream clients'
    to check; every file pinned from it is fixed by its SHA-256 here."""
    envelope = fetch(fill(DIST, 'dist', 'releases.json'))
    payload = json.loads(base64.b64decode(envelope['payload'], validate=True))
    if payload.get('format') != 2 or payload.get('role') != 'releases':
        raise ValueError('Unsupported Horizon releases list')
    if not payload.get('bases') or not all(b.startswith('https://dl.playhorizon.dev/') for b in payload['bases']):
        raise ValueError('Unexpected Horizon release bases')
    return payload


def commit(repo, ref):
    value = api(f'{repo}/commits/{ref}')
    date = value['commit']['committer']['date'][:10]
    return value['sha'], date


def sri(hex_digest):
    return 'sha256-' + base64.b64encode(bytes.fromhex(hex_digest)).decode()


def asset_pins(listed, tag, names):
    """{system: {url, hash}} for the files the list pins for `tag`, from its first base."""
    files = {f['name']: f['sha256'] for f in tag['files']}
    return {system: {'url': fill(listed['bases'][0], tag['tag'], name), 'hash': sri(files[name])}
            for system, name in names.items() if name in files}


def nix(*args):
    return subprocess.run(['nix', '--extra-experimental-features', 'nix-command flakes', *args],
                          text=True, capture_output=True, cwd=ROOT)


def source_hash(repo, rev):
    result = nix('flake', 'prefetch', '--json', f'github:{repo}/{rev}')
    if result.returncode:
        raise RuntimeError(result.stderr)
    return json.loads(result.stdout)['hash']


def cargo_hash(kind, pin, system):
    """The vendored crates' hash, from the mismatch Nix reports for a fake one."""
    expression = f'''
      let
        flake = builtins.getFlake "git+file://{ROOT}";
        pkgs = import flake.inputs.nixpkgs {{ system = "{system}"; }};
        pin = builtins.fromJSON {json.dumps(json.dumps({**pin, 'cargoHash': FAKE}))};
      in (pkgs.callPackage {HERE}/{kind}.nix ({{ inherit pin; }}
          // pkgs.lib.optionalAttrs ("{kind}" == "game") {{ horizon-mixins = null; wrapFolder = _: ""; }})).cargoDeps
    '''
    result = nix('build', '--no-link', '--impure', '--expr', expression)
    match = re.search(r'got:\s+(sha256-[A-Za-z0-9+/=]+)', result.stderr)
    if not match:
        raise RuntimeError(f'no cargo hash for {kind} {pin["rev"]}:\n{result.stderr[-3000:]}')
    return match.group(1)


def source_pin(kind, current, rev, version, system, repo=REPO, archive=None, **extra):
    """A source pin: the hashes are kept when the revision and the archive are the ones already
    pinned. `archive` ({url, hash}) is a source tarball the list pins; otherwise GitHub's."""
    if (current and current.get('rev') == rev and current.get('cargoHash')
            and current.get('url') == (archive or {}).get('url')):
        return {**current, 'version': version, **extra}
    pin = {'version': version, 'rev': rev, **(archive or {'hash': source_hash(repo, rev)}), **extra}
    pin['cargoHash'] = cargo_hash(kind, pin, system)
    return pin


def mixins_rev(rev):
    text = fetch(f'https://raw.githubusercontent.com/{REPO}/{rev}/launcher/src/native_mods.rs', raw=True).decode()
    literal = re.findall(r'\bMIXINS_REV: &str = "([0-9a-f]{40})";', text)
    if len(literal) == 1:
        return literal[0]
    # New launchers re-export the shared mod-package tool pin. Read it from
    # the same immutable launcher commit, never from a moving branch.
    if re.search(r'\bMIXINS_REV: &str = horizon_platform::mod_package::mixins_tool::REV;', text):
        shared = fetch(f'https://raw.githubusercontent.com/{REPO}/{rev}/crates/horizon-mod-package/src/mixins_tool.rs', raw=True).decode()
        literal = re.findall(r'\bpub const REV: &str = "([0-9a-f]{40})";', shared)
        if len(literal) == 1:
            return literal[0]
    raise ValueError('Unsupported Horizon mixins revision declaration')


def nightly_assets(listed, names):
    """The newest Nightly's archives, and for a platform it has none for, the newest listed
    Nightly's that has one (as upstream's launcher offers), labelled with that Nightly's version."""
    found = {}
    for number, tag in enumerate(nightlies(listed)):
        date = NIGHTLY.match(tag['tag']).group(1)
        for system, pin in asset_pins(listed, tag, names).items():
            if system not in found:
                found[system] = pin if number == 0 else {**pin, 'version': f'0-unstable-{date}'}
    return found


def nightlies(listed):
    """The list's Nightlies, newest first: the newest date wins, then the first listed."""
    found = [(NIGHTLY.match(t['tag']).group(1), -i, t) for i, t in enumerate(listed['tags']) if NIGHTLY.match(t['tag'])]
    return [t for _, _, t in sorted(found, key=lambda f: f[:2], reverse=True)]


def full_rev(listed, short):
    """A Nightly's source commit: the list's `horizon@<commit>` object, else GitHub's."""
    revs = [k.removeprefix('horizon@') for k in listed.get('objects', {}) if k.startswith('horizon@')]
    found = [r for r in revs if r.startswith(short)]
    if len(found) == 1:
        return found[0]
    return commit(REPO, short)[0]


def resolve(old, channels, system, check):
    listed = releases()
    launchers = [t for t in listed['tags'] if LAUNCHER_TAG.match(t['tag'])]
    launcher = max(launchers, key=lambda t: tuple(map(int, LAUNCHER_TAG.match(t['tag']).groups())))
    newest = nightlies(listed)[0]
    head, head_date = commit(REPO, 'main')
    launcher_version = launcher['tag'].removeprefix('launcher@')

    def game(tag):
        date, short = NIGHTLY.match(tag['tag']).groups()
        rev = full_rev(listed, short)
        source = listed.get('objects', {}).get(f'horizon@{rev}')
        if not source:
            raise ValueError(f'The releases list has no source archive for {tag["tag"]}')
        archive = {'url': fill(listed['bases'][0], 'objects', source['sha256']), 'hash': sri(source['sha256'])}
        return rev, date, {'release': f'nightly-{date}', 'nightly': f'{date} {rev[:7]}', 'archive': archive}

    wanted = {
        'stable': {'launcher': (commit(REPO, launcher['tag'])[0], launcher_version, {'release': launcher_version}),
                   'game': game(newest), 'bin': newest},
        'unstable': {'game': game(newest), 'bin': newest},
        'head': {'launcher': (head, f'{launcher_version}-unstable-{head_date}', {}),
                 'game': (head, head_date, {})},
    }
    new = json.loads(json.dumps(old))
    changes = []
    for channel in channels:
        for kind in ('launcher', 'game'):
            if kind not in wanted[channel]:
                continue
            rev, label, extra = wanted[channel][kind]
            current = old.get(kind, {}).get(channel)
            version = label if kind == 'launcher' else f'0-unstable-{label}'
            if current and current.get('rev') == rev and current.get('url') == extra.get('archive', {}).get('url'):
                continue
            changes.append(f'{kind} {channel}: {(current or {}).get("version")} -> {version} ({rev[:7]})')
            if not check:
                new.setdefault(kind, {})[channel] = source_pin('game' if kind == 'game' else 'launcher',
                                                               current, rev, version, system, **extra)
        if 'bin' in wanted[channel]:
            tag = wanted[channel]['bin']
            rev, date, _ = game(tag)
            pins = {'version': f'0-unstable-{date}', 'tag': tag['tag'], 'rev': rev,
                    'game': nightly_assets(listed, GAME_ASSETS), 'server': nightly_assets(listed, SERVER_ASSETS)}
            if old.get('bin', {}).get(channel) != pins:
                changes.append(f'bin {channel}: {old.get("bin", {}).get(channel, {}).get("version")} -> '
                               f'{pins["version"]} ({rev[:7]})')
                new.setdefault('bin', {})[channel] = pins
    # The launcher's prebuilt release and the horizon-mixins its native-mod builds use.
    if 'stable' in channels:
        pins = {'version': launcher_version, 'assets': asset_pins(listed, launcher, LAUNCHER_ASSETS)}
        if old.get('bin', {}).get('launcher') != pins:
            changes.append(f'bin launcher: {old.get("bin", {}).get("launcher", {}).get("version")} -> '
                           f'{launcher_version}')
            new.setdefault('bin', {})['launcher'] = pins
        rev = mixins_rev(wanted['stable']['launcher'][0])
        current = old.get('mixins')
        if not current or current.get('rev') != rev:
            date = commit(MIXINS, rev)[1]
            changes.append(f'mixins: {(current or {}).get("rev", "-")[:7]} -> {rev[:7]}')
            if not check:
                new['mixins'] = source_pin('mixins', current, rev, f'0.6.0-unstable-{date}', system, repo=MIXINS)
    return new, changes


def main():
    global REPLAY, CAPTURE
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--check', action='store_true')
    parser.add_argument('--channel', action='append', choices=['stable', 'unstable', 'head'])
    parser.add_argument('--system', default=None, help='where the cargo hashes are computed (default: this one)')
    parser.add_argument('--write-snapshot', type=Path)
    parser.add_argument('--snapshot', type=Path)
    parser.add_argument('--apply', action='store_true', help='Apply a frozen snapshot (default without snapshot options)')
    args = parser.parse_args()
    if args.snapshot and args.write_snapshot:
        parser.error('Choose one snapshot mode')
    if args.snapshot:
        snapshot = json.loads(args.snapshot.read_text())
        if snapshot.get('version') != 1 or snapshot.get('repository') != REPO or not isinstance(snapshot.get('responses'), dict):
            raise ValueError('Invalid Horizon snapshot')
        REPLAY = snapshot['responses']
    if args.write_snapshot:
        CAPTURE = {}
    snapshot_mode = bool(args.snapshot or args.write_snapshot)
    check = args.check or (snapshot_mode and not args.apply)
    system = args.system or nix('eval', '--impure', '--raw', '--expr', 'builtins.currentSystem').stdout.strip()
    old = json.loads(SOURCES.read_text()) if SOURCES.exists() else {}
    new, changes = resolve(old, args.channel or ['stable', 'unstable', 'head'], system, check)
    if args.write_snapshot:
        args.write_snapshot.write_text(json.dumps({'version': 1, 'repository': REPO, 'responses': CAPTURE}, indent=2) + '\n')
    if not snapshot_mode:
        for change in changes:
            print(('update available ' if check else 'horizon: ') + change)
    if not check and changes:
        new['updated'] = dt.datetime.now(dt.timezone.utc).strftime('%Y-%m-%d')
        SOURCES.write_text(json.dumps(new, indent=2, sort_keys=True) + '\n')
    if snapshot_mode:
        print(json.dumps({'changes': changes, 'applied': not check and bool(changes)}))
    elif not changes:
        print('horizon: up to date')
    return 0


if __name__ == '__main__':
    sys.exit(main())
