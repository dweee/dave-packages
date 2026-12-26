{ lib, fetchFromGitHub, glances }:
# nixpkgs has 5.0.0.1; this moves it to 5.0.1. Drop once the pinned nixpkgs
# carries glances >= 5.0.1. Offered on x86_64-linux only: its consumers are
# x86_64, and the aarch64-linux build failed in the tested gate.
assert lib.versionAtLeast glances.version "5";
if lib.versionAtLeast glances.version "5.0.1" then glances else
glances.overridePythonAttrs (_: {
  version = "5.0.1";
  src = fetchFromGitHub {
    owner = "nicolargo";
    repo = "glances";
    tag = "v5.0.1";
    hash = "sha256-sqKlkHtNzWxDQjP3xQVsA+DeDl8MxzzkC9TQZ+xgbmE=";
  };
})
