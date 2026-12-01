# Omamobile on NixOS

[Omamobile](https://github.com/derekross/omamobile) runs Omarchy on phones:
Hyprland, Omarchy's QuickShell shell and a phone profile of shell plugins. It
is built for Arch Linux ARM. This directory packages the parts that are not
tied to Omamobile's phones and exposes them as a NixOS session.

| Attribute | What it is |
| --- | --- |
| `omamobile-shell` | `packages/omamobile-shell`: the plugins (bar, quick settings, launcher, switcher, home screens, back gesture, keyboard, voice, calls, permission sheet), the phone profile, `hypr/phone.lua`, squeekboard layouts, user units and helpers |
| `omamobile-owl-widgets` | The home screen's OWL widgets (Simon Schubert's omarchy-widgets at Omamobile's pinned commit, checked against its index) |
| `omarchy-omamobile` | Omarchy 4.5.0 from nixarchy's recipe, with Omamobile's Omarchy patch series (`packages/omamobile-omarchy/patches`) |
| `hyprland-omamobile` | nixpkgs' Hyprland with Omamobile's and Omarchy's Hyprland patches (DPMS retry, rotation hold, lock surface after a turn) |
| `squeekboard` | nixpkgs' squeekboard with a Rust build fix (`nix/host-fixes.nix`) |
| `nixosModules.omarchy-mobile` | `programs.omarchy-mobile`: the session, its user setup and units |

## Omarchy

Omarchy itself comes from [nixarchy](https://github.com/olafkfreund/nixarchy)
(MIT), which vendors basecamp/omarchy as a store tree with NixOS paths.
`nixarchy-omarchy.nix` calls nixarchy's recipe from a non-flake input pinned
to its tag `v4.5.0-4`, the last one on Omarchy 4.5.0: Omamobile's series
applies to 4.5.0 at fuzz 0, and 11 of its 35 patches fail on 4.6.0-rc1.
nixarchy's flake and modules are not used. They configure a whole desktop
distribution (input methods, Docker, firewall, boot splash) and take Hyprland
from hyprwm's branch. Only `omarchy` is built from the recipe, with this
package set's Hyprland and QuickShell. nixarchy's QuickShell 0.3.2 unlock fix
is kept.

The series is applied in the patch phase, before nixarchy's install phase.
One nixarchy patch (903, notification delegation) shares a context line with
Omamobile's 0019 (`forget` over IPC); `omarchy.nix` sets that line aside
during the install phase and restores it after. `omarchy-update` is replaced
by a message: a host using this is built from its configuration elsewhere,
neither through Omamobile's pacman wrapper nor nixarchy's `nh os switch`.

## The session

`programs.omarchy-mobile.enable` adds an "Omarchy Mobile" entry to
`services.displayManager.sessionPackages`. It does not change the greeter or
the host's other sessions.

At each login of the session, before uwsm starts Hyprland, the launcher:

1. copies the `seedConfigs` subset of Omarchy's `config/` into `~/.config`
   where the user has no file yet. Upstream seeds all of it; git, starship,
   tmux, btop and the terminal configurations are left out so they do not
   collide with Home Manager;
2. sets the first Omarchy theme (`theme`) once;
3. runs `omamobile-setup-user`, whose steps run once each (Omarchy's
   `omarchy-done` markers). It links the plugins, seeds the phone profile,
   adds `phone.lua` to `~/.config/hypr/looknfeel.lua`, links the squeekboard
   layouts and starts the keyboard from Omarchy's autostart.

Links written into the home name `/run/current-system/sw/share/omamobile`,
which the module adds to the system profile, so they follow each generation.
Omamobile's `environment.d` variables are set for this session only.
`omamobile-osk-guard`, `-sleepd`, `-doubletap` and the weather timer start with
`graphical-session.target`, only where `XDG_CURRENT_DESKTOP=Hyprland`. Vendor
`.wants` links are removed from the package. squeekboard's
`mobi.phosh.OSK.service` drop-in is not installed, because Phosh's keyboard
uses the same unit.

`programs.uwsm` is enabled without compositor entries, so the greeter lists no
plain Hyprland sessions. Its module selects dbus-broker.

## Not packaged

These Omamobile packages target its own phones and are not packaged:
`device-*`, the kernel, modem (`omamobile-mmd`, `-modem*`, telephony), fingerprint,
GNSS, sensors, audio and speaker tuning, firstboot, boot update and the
mirror and keyring. The NFC opener and the polkit rule for Arch Linux ARM's
second wheel account stay as data under `share/omamobile/shell/optional`.
`omamobile-apps` is reduced to Loupe, Maps and Files (`extraPackages`): the
camera, Phone and Messages apps need Omamobile's hardware stack. The
`omamobile.update` plugin is removed from the profile, because it drives
pacman.

Upstream's `test/all` needs Arch's QML test runner and Omarchy's tree, so it
does not run here. The install check covers manifests, the profile, the
layouts and the path rewrites.

## Licences

Omamobile is MIT, and its squeekboard layouts are GPL-3.0-or-later. nixarchy,
Omarchy and omarchy-widgets are MIT. Hyprland is BSD-3-Clause.
