{
  lib,
  buildPythonPackage,
  fetchPypi,
  hatchling,
  invisible-core,
  greenlet,
  platformdirs,
  psutil,
  pyee,
}:
buildPythonPackage rec {
  pname = "invisible-playwright";
  version = "0.45.0";
  pyproject = true;

  src = fetchPypi {
    pname = "invisible_playwright";
    inherit version;
    hash = "sha256-IIKNoLKuIPxUsnmRewgFUJqPALmOXA8w4FY0HzujYkM=";
  };

  build-system = [hatchling];

  # Since 0.45 the package carries its own Playwright client and Juggler server,
  # so neither the playwright package nor Node is needed.
  dependencies = [
    invisible-core
    greenlet
    platformdirs
    psutil
    pyee
  ];

  pythonImportsCheck = ["invisible_playwright"];

  doCheck = false;

  meta = {
    description = "Playwright wrapper for a patched stealth Firefox";
    homepage = "https://github.com/feder-cr/invisible_playwright";
    license = lib.licenses.mit;
  };
}
