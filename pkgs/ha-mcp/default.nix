{
  lib,
  python3Packages,
  ha-mcp,
  fetchFromGitHub,
}:
let
  skills = fetchFromGitHub {
    owner = "homeassistant-ai";
    repo = "skills";
    rev = "bc73bdac9f2be4b7e62bb3fcfe8b826050dcf851";
    hash = "sha256-IgZfwQDH36McOJMdrmEOwGOiEg94Nem7aBuHYHckSz4=";
  };
in
ha-mcp.overridePythonAttrs (old: {
  # Keep nixpkgs' release source, including its bundled skill content.
  patches = (old.patches or [ ]) ++ [
    ./guidance-platform-tests.patch
    ./json-decoder-recursion-test.patch
    ./wildcard-port-test-fixtures.patch
    ./listener-order.patch
  ];
  # With pytest 9.2 the tests of the bundled Home Assistant component fail while
  # monkeypatch cleans up after them. They passed with 9.1.
  pytestFlags =
    (old.pytestFlags or [ ])
    ++ lib.optional (lib.versionAtLeast python3Packages.pytest.version "9.2") "--ignore-glob=*/test_component_*";
  postPatch = (old.postPatch or "") + ''
    mkdir -p src/ha_mcp/resources
    cp -a ${skills}/. src/ha_mcp/resources/skills-vendor/
  '';
})
