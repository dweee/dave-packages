# Drop this overlay (and nix/mopidy/*.patch) when nixpkgs #543550
# (mopidy 3.4.2 → 4.0.2) is in flake.lock. mopidy-spotify 5.0 needs mopidy >= 4;
# nixpkgs is still 5.0.0a3, whose tests die on pytest 9.
#
# After the drop: keep mopidy-tidal out of extensionPackages until upstream
# ships a Mopidy 4 release (Pydantic models; nixpkgs marks it broken).
# Iris is still 3.70.0, patched below for Mopidy 4.
# Check upstream pins, or prepare a reviewed candidate, with scripts/update-mopidy.py.
_final: prev: let
  inherit (prev) lib;
  py = prev.mopidyPackages.python.pkgs;
  mopidyPackages = prev.mopidyPackages.overrideScope (self: super: {
    mopidy = super.mopidy.overridePythonAttrs (_old: {
      version = "4.0.5";
      src = prev.fetchFromGitHub {
        owner = "mopidy";
        repo = "mopidy";
        tag = "v4.0.5";
        hash = "sha256-2lRdnrAV2WUvC0vQbuWqm3KiI6cm2LKyYi+475YHquM=";
      };
      patches = [];
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies =
        (with py; [
          cyclopts
          gst-python
          httpx
          platformdirs
          pydantic
          pygobject3
          pykka
          rich
          tornado
        ])
        ++ lib.optionals (!prev.stdenv.hostPlatform.isDarwin) [py.dbus-python];
      # hydraPlatforms is empty; gst fixture tests need a real pipeline.
      doCheck = false;
    });

    mopidy-spotify = super.mopidy-spotify.overridePythonAttrs (_old: {
      version = "5.0.1";
      src = prev.fetchFromGitHub {
        owner = "mopidy";
        repo = "mopidy-spotify";
        tag = "v5.0.1";
        hash = "sha256-lrbQFEEEv7vw2dvx26DDEh9k/VUomcpCAYeS85uRKY8=";
      };
      patches = [];
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.pykka
        py.requests
      ];
    });

    mopidy-local = super.mopidy-local.overridePythonAttrs (_old: {
      version = "4.0.1";
      src = prev.fetchPypi {
        pname = "mopidy_local";
        version = "4.0.1";
        hash = "sha256-C+zGi81jfzmo6J9izaSJ/rdjVCeQZcNnPR+/agvrVwg=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.uritools
      ];
    });

    mopidy-mpd = super.mopidy-mpd.overridePythonAttrs (_old: {
      version = "4.1.0";
      src = prev.fetchPypi {
        pname = "mopidy_mpd";
        version = "4.1.0";
        hash = "sha256-ALKRz5ScSsk9nddkAiYgs+dznpZOupXSgUd/PTXTiWg=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.pygobject3
        py.pykka
        py.rich
      ];
    });

    mopidy-mpris = super.mopidy-mpris.overridePythonAttrs (_old: {
      version = "4.0.0";
      src = prev.fetchPypi {
        pname = "mopidy_mpris";
        version = "4.0.0";
        hash = "sha256-6cQlXxqno96SMQqlheAY3SkttVpEoVJmPjGndcJ4qQA=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.pydbus
      ];
    });

    mopidy-notify = super.mopidy-notify.overridePythonAttrs (old: {
      postPatch =
        (old.postPatch or "")
        + ''
          substituteInPlace mopidy_notify/frontend.py \
            --replace-fail 'from mopidy.core.listener import CoreListener' 'from mopidy.core import CoreListener'
        '';
      dependencies = [
        self.mopidy
        py.pydbus
        py.requests
      ];
    });

    mopidy-podcast = super.mopidy-podcast.overridePythonAttrs (_old: {
      version = "4.0.1";
      src = prev.fetchPypi {
        pname = "mopidy_podcast";
        version = "4.0.1";
        hash = "sha256-hYNBK+eLmOEdJhUzsT/mFAhcEZvpRuLjlrPlGc0JYxY=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.cachetools
        py.uritools
      ];
    });

    mopidy-scrobbler = super.mopidy-scrobbler.overridePythonAttrs (_old: {
      version = "3.1.1";
      src = prev.fetchPypi {
        pname = "mopidy_scrobbler";
        version = "3.1.1";
        hash = "sha256-A69tIDeEYn6FztOtBnDkX/CksHorpR2guNEFwbhFt48=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [self.mopidy py.pylast];
    });

    mopidy-somafm = super.mopidy-somafm.overridePythonAttrs (_old: {
      version = "2.1.0";
      src = prev.fetchPypi {
        pname = "mopidy_somafm";
        version = "2.1.0";
        hash = "sha256-d7yr3jbZ28Sj5I06i34xvxZtXnynW5f6+Iem5lQ6EZ4=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [self.mopidy];
    });

    mopidy-soundcloud = super.mopidy-soundcloud.overridePythonAttrs (_old: {
      version = "4.0.0";
      src = prev.fetchFromGitHub {
        owner = "mopidy";
        repo = "mopidy-soundcloud";
        tag = "v4.0.0";
        hash = "sha256-3t04O9jtFe4VNl9im1sC/FY4/tTD+yQIfd+vh02VD3E=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.beautifulsoup4
        py.requests
      ];
    });

    mopidy-listenbrainz = super.mopidy-listenbrainz.overridePythonAttrs (_old: {
      version = "0.4.2";
      src = prev.fetchFromGitHub {
        owner = "suaviloquence";
        repo = "mopidy-listenbrainz";
        tag = "v0.4.2";
        hash = "sha256-H9pvnvbECFoGTJ5Uy40mrdTqCaCknvT5JKM09u6FWVQ=";
      };
      dependencies = [
        self.mopidy
        py.musicbrainzngs
        py.pykka
      ];
    });

    mopidy-youtube = super.mopidy-youtube.overridePythonAttrs (_old: {
      version = "4.0.4";
      # The PyPI archive lacks tests/support.
      src = prev.fetchFromGitHub {
        owner = "natumbri";
        repo = "mopidy-youtube";
        tag = "v4.0.4";
        hash = "sha256-/0kehIM60pAQld4dYHAE+bdSdGRzHO5tmeeqYzDXnC0=";
      };
      # 4.0.4 already defaults to yt_dlp; nixpkgs' substitutions no longer apply.
      postPatch = "";
      # nixpkgs also lists tests/test_api.py, which 4.0.4 removed; the other two need the network.
      disabledTestPaths = ["tests/test_backend.py" "tests/test_youtube.py"];
      dependencies = [
        self.mopidy
        py.beautifulsoup4
        py.cachetools
        py.pykka
        py.requests
        py.setuptools_80
        py.ytmusicapi
        py.yt-dlp
      ];
    });

    mopidy-jellyfin = super.mopidy-jellyfin.overridePythonAttrs (_old: {
      dependencies = [
        self.mopidy
        py.requests
        py.unidecode
        py.websocket-client
      ];
    });

    mopidy-tunein = super.mopidy-tunein.overridePythonAttrs (old: {
      version = "2.0.0";
      pyproject = true;
      format = null;
      src = prev.fetchPypi {
        pname = "mopidy_tunein";
        version = "2.0.0";
        hash = "sha256-90aDymPH1ZhS8ks2Ya+jEwP9vcGvXRFVKfxAA+T9R6M=";
      };
      build-system = with py; [
        setuptools
        setuptools-scm
      ];
      dependencies = [
        self.mopidy
        py.httpx
        py.pykka
      ];
      nativeCheckInputs = (old.nativeCheckInputs or []) ++ [
        py.pytestCheckHook
        py.pytest-httpx
      ];
      pythonImportsCheck = ["mopidy_tunein.actor"];
    });

    # 3.70.0, the newest release, imports modules that Mopidy 4 removed. The patch
    # is upstream master (7d6aecbd, 4954f6de) plus two fixes from its open pull
    # request 1032; the PyPI archive is kept for the built web assets.
    mopidy-iris = super.mopidy-iris.overridePythonAttrs (old: {
      patches = (old.patches or []) ++ [./mopidy/iris-mopidy-4.patch];
      dependencies =
        (old.dependencies or old.propagatedBuildInputs or [])
        ++ [py.packaging];
      pythonImportsCheck = ["mopidy_iris.core"];
    });

    mopidy-tidal = super.mopidy-tidal.overridePythonAttrs (old: {
      meta = old.meta // {broken = true;};
    });
  });
in {
  inherit mopidyPackages;
  inherit
    (mopidyPackages)
    mopidy
    mopidy-bandcamp
    mopidy-iris
    mopidy-jellyfin
    mopidy-listenbrainz
    mopidy-local
    mopidy-mpd
    mopidy-mpris
    mopidy-notify
    mopidy-podcast
    mopidy-scrobbler
    mopidy-somafm
    mopidy-soundcloud
    mopidy-spotify
    mopidy-tidal
    mopidy-tunein
    mopidy-youtube
    ;
}
