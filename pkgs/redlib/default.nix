{
  lib,
  cacert,
  fetchFromGitHub,
  rustPlatform,
  cmake,
  git,
  go,
  perl,
  pkg-config,
  zstd,
}:
# The maintained Redlib fork github.com/Nachtalb/redlib plus named MAIN FEEDS.
# See README.md here before moving the pin.
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "redlib";
  version = "2026.1210.1";

  src = fetchFromGitHub {
    owner = "Nachtalb";
    repo = "redlib";
    rev = "e3deb34d39408d7548c212423a2c71812824f759";
    hash = "sha256-k0Bl44D0m+sXaFYTrIHDtWgLnN8KnzngUPb37Ol8SC8=";
  };

  patches = [ ./named-feeds.patch ];

  cargoHash = "sha256-nDGwXOIb7JjnV9mvghUoh6qe/3OSiBKL+S1iUASNf90=";

  # cmake is only for btls-sys (BoringSSL); do not run cmake against the Rust crate.
  dontUseCmakeConfigure = true;

  nativeBuildInputs = [
    rustPlatform.bindgenHook
    cmake
    git
    go
    perl
    pkg-config
  ];

  buildInputs = [ zstd ];

  postInstall = ''
    install --mode=444 -D contrib/redlib.service $out/lib/systemd/system/redlib.service
    substituteInPlace $out/lib/systemd/system/redlib.service \
      --replace-fail "/usr/bin/redlib" "$out/bin/redlib"
  '';

  # These need Reddit, which the build sandbox cannot reach.
  checkFlags = map (test: "--skip=${test}") [
    "backends::live_tests::test_gql_popular"
    "backends::live_tests::test_gql_post_comments"
    "backends::live_tests::test_gql_posts_by_ids"
    "backends::live_tests::test_gql_search"
    "backends::live_tests::test_gql_search_comments"
    "backends::live_tests::test_gql_search_communities"
    "backends::live_tests::test_gql_search_media"
    "backends::live_tests::test_gql_search_people"
    "backends::live_tests::test_gql_subreddit_feed"
    "backends::live_tests::test_gql_subreddit_info"
    "backends::live_tests::test_gql_user"
    "backends::live_tests::test_gql_wiki"
    "backends::live_tests::test_json_all"
    "backends::live_tests::test_json_all_new"
    "backends::live_tests::test_json_path_block_keeps_the_emulation"
    "backends::tests::test_banned_sub"
    "backends::tests::test_gated_sub"
    "backends::tests::test_localization_popular"
    "backends::tests::test_private_sub"
    "client::tests::test_obfuscated_share_link"
    "oauth::tests::test_mobile_spoof_backend"
    "oauth::tests::test_oauth_client"
    "oauth::tests::test_oauth_client_refresh"
    "oauth::tests::test_oauth_headers_len"
    "oauth::tests::test_oauth_token_exists"
    "subreddit::tests::test_fetching_subreddit"
    "subreddit::tests::test_gated_and_quarantined"
    "subreddit::tests::test_left_out_names_the_members_of_no_combined_feed"
    "subreddit::tests::test_short_link_sub_finds_the_subreddit_of_an_nsfw_post"
    "user::tests::test_fetching_user"
    "utils::tests::test_fetching_nsfw_subreddit"
    "utils::tests::test_fetching_ws"
  ];

  env = {
    # A source archive has no git metadata. Show the release version and keep
    # the commit, which the error page compares with the fork's main branch.
    GIT_HASH = finalAttrs.src.rev;
    REDLIB_RELEASE = "1";
    SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-bundle.crt";
    ZSTD_SYS_USE_PKG_CONFIG = "1";
  };

  meta = {
    description = "Private front-end for Reddit (Nachtalb fork; named MAIN FEEDS)";
    homepage = "https://github.com/Nachtalb/redlib";
    license = lib.licenses.agpl3Only;
    mainProgram = "redlib";
  };
})
