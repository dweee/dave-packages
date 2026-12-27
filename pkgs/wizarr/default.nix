# Native Wizarr: Python deps from uv.lock via uv2nix, frontend via npm.
{
  lib,
  stdenv,
  pkgs,
  fetchFromGitHub,
  buildNpmPackage,
  python313,
  curl,
  gettext,
  makeWrapper,
  uv2nix,
  pyproject-nix,
  pyproject-build-systems,
}:
let
  version = "2026.12.2";

  src = fetchFromGitHub {
    owner = "wizarrrr";
    repo = "wizarr";
    rev = "refs/tags/v${version}";
    hash = "sha256-a2jrSaXAtZsIy30kdBEWtaVl1BJCpHEZBK4mUOyowuY=";
  };

  # The same source fetched by the evaluator, so that reading the lock files is
  # not import-from-derivation.
  srcTree = builtins.fetchTree {
    type = "tarball";
    inherit (src) url;
    narHash = src.outputHash;
  };

  upstreamPyproject = lib.importTOML "${srcTree}/pyproject.toml";

  # uv ≥0.9 writes `default-groups` on the virtual root package; uv2nix's
  # package parser rejects unknown keys, so drop it before loading.
  uvLock =
    let
      raw = lib.importTOML "${srcTree}/uv.lock";
    in
    raw // { package = map (pkg: removeAttrs pkg [ "default-groups" ]) raw.package; };

  workspace = uv2nix.lib.workspace.loadWorkspace {
    workspaceRoot = srcTree;
    inherit uvLock;
    pyproject = lib.recursiveUpdate upstreamPyproject {
      tool.uv = (upstreamPyproject.tool.uv or { }) // {
        extra-build-dependencies = {
          flask-apscheduler = [ "setuptools" ];
        };
      };
    };
  };

  overlay = workspace.mkPyprojectOverlay {
    sourcePreference = "wheel";
  };

  python = python313;

  pythonBase = pkgs.callPackage pyproject-nix.build.packages {
    inherit python;
  };

  pythonSet = pythonBase.overrideScope (
    lib.composeManyExtensions [
      pyproject-build-systems.overlays.wheel
      overlay
    ]
  );

  # Wizarr is a flat app tree (app/, run.py), not a setuptools package; ship sources and
  # only install third-party deps from uv.lock into the virtualenv.
  wizarrLock = lib.head (lib.filter (p: p.name == "wizarr") uvLock.package);
  # Dependencies for another interpreter (brotlicffi, PyPy only) are not in the set.
  runtimeDeps = lib.genAttrs (lib.filter (name: pythonSet ? ${name}) (
    map (dep: dep.name) wizarrLock.dependencies
  )) (_: [ ]);

  pythonEnv = pythonSet.mkVirtualEnv "wizarr-env" runtimeDeps;

  frontend = buildNpmPackage {
    pname = "wizarr-frontend";
    inherit version src;

    sourceRoot = "${src.name}/app/static";

    npmDepsHash = "sha256-4uVl20KxI6e+2ujsdNRcbCdFYLY/2L16L/QCR4Ir4cA=";

    env.CYPRESS_INSTALL_BINARY = "0";
    makeCacheWritable = true;
    dontNpmInstall = true;

    installPhase = ''
      runHook preInstall
      mkdir -p $out
      # `npm run build` copies the vendor scripts to js/vendor and the fonts to
      # css/files, so node_modules is not needed at runtime.
      cp -r css js $out/
      runHook postInstall
    '';
  };
in
stdenv.mkDerivation {
  pname = "wizarr";
  inherit
    version
    src
    pythonEnv
    frontend
    ;

  nativeBuildInputs = [ makeWrapper ];

  buildInputs = [
    pythonEnv
    curl
    gettext
  ];

  # Mirrors upstream multi-stage Dockerfile (deps are Nix-built via uv2nix).
  buildPhase = ''
    runHook preBuild
    ${pythonEnv}/bin/pybabel compile --use-fuzzy -d app/translations
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/wizarr $out/bin $out/share/wizarr
    cp -r app run.py gunicorn.conf.py migrations wizard_steps babel.cfg $out/lib/wizarr/
    cp -r ${frontend}/css ${frontend}/js $out/lib/wizarr/app/static/
    cp -r wizard_steps $out/share/wizarr/default_wizard_steps

    makeWrapper ${pythonEnv}/bin/gunicorn $out/bin/wizarr \
      --add-flags --config \
      --add-flags gunicorn.conf.py \
      --chdir "$out/lib/wizarr" \
      --prefix PATH : "${lib.makeBinPath [ curl ]}" \
      --set FLASK_ENV production \
      --argv0 wizarr-gunicorn

    runHook postInstall
  '';

  passthru = {
    inherit pythonEnv frontend;
    tests.version = pkgs.runCommand "wizarr-test-version" { nativeBuildInputs = [ pythonEnv ]; } ''
      ${pythonEnv}/bin/python -c "import flask, gunicorn; print('${version}')" > $out
    '';
  };

  meta = with lib; {
    description = "User invitation and management for Jellyfin, Plex, Emby, and friends";
    homepage = "https://wizarr.dev/";
    license = licenses.mit;
    maintainers = [ ];
    platforms = platforms.linux;
    mainProgram = "wizarr";
  };
}
