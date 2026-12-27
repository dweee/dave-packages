{
  lib,
  buildGoModule,
  fetchFromGitHub,
  go_1_26,
}:
buildGoModule.override {go = go_1_26;} rec {
  pname = "spank";
  version = "1.3.0-unstable-2026-12-26";

  src = fetchFromGitHub {
    owner = "taigrr";
    repo = "spank";
    rev = "a8fce7d8ec57081c633eaeecf9c1148f422c928d";
    hash = "sha256-GGlbz1NEnK76EQ1ALaE5Iwi9G2Q9XpfmKcI0JQQAaVY=";
  };

  vendorHash = "sha256-7kF9yM952tWcrRRqxAxpfo5430VHloCVCIIwLxw5Mqk=";

  ldflags = ["-s" "-w"];

  doCheck = false;

  meta = {
    description = "Yells 'ow!' when you slap the laptop";
    homepage = "https://github.com/taigrr/spank";
    license = lib.licenses.mit;
    platforms = ["aarch64-darwin"];
    mainProgram = "spank";
  };
}
