{
  ha-mcp,
  fetchFromGitHub,
}:
let
  skills = fetchFromGitHub {
    owner = "homeassistant-ai";
    repo = "skills";
    rev = "8ef001ece48c9cddc79fe037a31bdf8233ec5afc";
    hash = "sha256-DgUbKQWKXG60cC4s1SA3xJb3lzIjEkf0mT+30SUgMDY=";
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
  postPatch = (old.postPatch or "") + ''
    mkdir -p src/ha_mcp/resources
    cp -a ${skills}/. src/ha_mcp/resources/skills-vendor/
    # Since 9.2 pytest's monkeypatch deletes an attribute that an object only forwards
    # to another one, instead of setting the old value again. Many tests here patch
    # such objects; go back to what 9.1 did.
    cat >> tests/src/unit/conftest.py <<'CONFTEST'


    import _pytest.monkeypatch

    if hasattr(_pytest.monkeypatch, "_is_data_descriptor"):
        _pytest.monkeypatch._is_data_descriptor = lambda cls, name: True
    CONFTEST
  '';
})
