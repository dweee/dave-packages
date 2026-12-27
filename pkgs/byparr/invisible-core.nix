{
  lib,
  buildPythonPackage,
  fetchPypi,
  hatchling,
  maxminddb,
  platformdirs,
  psutil,
  pysocks,
  requests,
  tzdata,
}:
buildPythonPackage rec {
  pname = "invisible-core";
  version = "55.50.0";
  pyproject = true;

  src = fetchPypi {
    pname = "invisible_core";
    inherit version;
    hash = "sha256-EdDiCK1WP3C6/Pi+4/HQD9Dr/o3oPV+W+IkMGPMbAdM=";
  };

  build-system = [hatchling];

  dependencies = [
    maxminddb
    platformdirs
    psutil
    pysocks
    requests
    tzdata
  ];

  pythonImportsCheck = ["invisible_core"];

  doCheck = false;

  meta = {
    description = "Stealth Firefox profile config, engine download, proxy, and geo for invisible-playwright";
    homepage = "https://github.com/feder-cr/invisible_core";
    license = lib.licenses.mit;
  };
}
