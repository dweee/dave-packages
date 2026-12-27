{
  lib,
  buildGoModule,
  fetchFromGitHub,
  makeWrapper,
  chromium,
  xvfb,
}:
buildGoModule rec {
  pname = "flaresolverr-go";
  version = "0.11.1";

  src = fetchFromGitHub {
    owner = "Rorqualx";
    repo = "flaresolverr-go";
    rev = "v${version}";
    hash = "sha256-i6wGX5IuqFnBPNytuYksc34buzxqVYgEfx4kTnA5AcI=";
  };

  vendorHash = "sha256-pT4z6DT4R+GI9wIpCQBFQG6imE35Wy4VT49XOE6KQvk=";

  subPackages = [ "cmd/flaresolverr" ];

  ldflags = [
    "-s"
    "-w"
    "-X github.com/Rorqualx/flaresolverr-go/pkg/version.Version=${version}"
  ];

  nativeBuildInputs = [ makeWrapper ];

  # Rod downloads Chromium at runtime unless BROWSER_PATH is set. Keep nixpkgs
  # chromium as-is (no override) and put Xvfb on PATH for HEADLESS=false.
  postInstall = ''
    mv $out/bin/flaresolverr $out/bin/flaresolverr-go
    wrapProgram $out/bin/flaresolverr-go \
      --set-default BROWSER_PATH ${lib.getExe chromium} \
      --prefix PATH : ${
        lib.makeBinPath [
          chromium
          xvfb
        ]
      }
  '';

  doCheck = false;

  meta = {
    description = "Cloudflare bypass proxy (Go/Rod edition of FlareSolverr)";
    homepage = "https://github.com/Rorqualx/flaresolverr-go";
    license = lib.licenses.unfreeRedistributable;
    mainProgram = "flaresolverr-go";
    platforms = lib.platforms.linux;
  };
}
