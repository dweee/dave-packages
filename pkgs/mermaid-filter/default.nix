{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  makeWrapper,
}:
buildNpmPackage rec {
  pname = "mermaid-filter";
  version = "1.4.7";

  src = fetchFromGitHub {
    owner = "raghur";
    repo = "mermaid-filter";
    rev = "v${version}";
    hash = "sha256-GG2RWr5nVe6PCcTEJLmPyKL2j7ggSyNnHZAffNvPukg=";
  };

  npmDepsHash = "sha256-Hj4h8xTch2Z3ByUhxzPhbCTSXNOXuTXC6XUrBkRvQ/U=";

  # This package is a simple Node CLI, no build step required
  dontNpmBuild = true;

  nativeBuildInputs = [makeWrapper];

  # Avoid puppeteer attempting to download a browser during the build
  env.PUPPETEER_SKIP_DOWNLOAD = "true";

  # Wrap the CLI to set a reasonable default browser if available at runtime
  postInstall = ''
    wrapProgram $out/bin/mermaid-filter \
      --set-default PUPPETEER_SKIP_DOWNLOAD true \
      --run 'source ${./find-browser.sh}'
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    bash ${./test-browser.sh} "$out/bin/mermaid-filter"
    runHook postInstallCheck
  '';

  meta = with lib; {
    description = "Pandoc filter to render Mermaid diagrams in markdown using mermaid-cli";
    longDescription = ''
      A Pandoc filter that adds support for Mermaid diagrams in markdown fences.
      It shells out to mermaid-cli (mmdc) under the hood. See usage docs on npm/GitHub.
    '';
    homepage = "https://github.com/raghur/mermaid-filter";
    license = licenses.bsd2; # BSD-2-Clause
    maintainers = [];
    platforms = platforms.unix;
    mainProgram = "mermaid-filter";
  };
}
