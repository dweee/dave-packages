# Tuwunel authenticated media redirects

This package overrides nixpkgs' `matrix-tuwunel` to upstream v2.1.1 (pinned
source and cargo hash, so a nixpkgs bump cannot change the version) and patches it to support HTTP 307
redirects for authenticated media downloads and thumbnails. With
`media_allow_redirect = true`, eligible S3 objects use five-minute signed URLs.
Authentication still runs before storage access; responses containing signed
URLs use `Cache-Control: private, no-store`.

New media writes preserve sanitized Content-Type and Content-Disposition,
including multipart uploads and generated thumbnails. A HEAD request checks
object existence and headers before redirecting. Uploads, cold federation
fetches and server-to-server federation endpoints retain their existing paths.

Local-only media, unavailable objects, old objects without expected headers,
alternate filename requests and strict media policies use the normal proxy.
The patch does not migrate existing storage.

## Build and configure

```sh
nix build .#matrix-tuwunel
```

The package retains nixpkgs' Rust tests and adds a disposable loopback S3 fixture
with synthetic credentials. The fixture checks authentication, signed URLs,
headers, route aliases, thumbnails, multipart writes and fallback behavior.
The exported package depends on that validation.

Rust tests run serially because each database test starts a CPU-scaled worker
pool, and simultaneous pools can exhaust a container's task limit. Compilation
remains parallel. One race-prone test,
`integrity::tests::mappings::joined_members_read_an_outlier_copy_found_before_a_damaged_mapping`,
is skipped; it still exists in v2.1.1.

The build adds the `email` and `s3_storage` features to nixpkgs' list. nixpkgs
also enables `livekit`, which is inherited unchanged. Deployments that run a
separate LiveKit and lk-jwt-service only advertise it through
`well_known.livekit_url`.

Upstream 2.1.1 changed a LiveKit default (MSC4595): with native LiveKit, callers
from other servers are receive-only unless their server matches
`remote_publish_servers` under `[global.livekit]`; `['.*']` restores the 2.1.0
behaviour. lk-jwt-service made the same change in 0.11.0 through
`LIVEKIT_REMOTE_CAN_PUBLISH_HOMESERVERS`. `well_known.livekit_url`, when set,
must now be a full HTTPS URL or the server does not start.

Configure the existing Matrix service to use this package. Supply S3 credentials
through its runtime secret mechanism, with a private bucket and the correct
regional endpoint. Enable redirects only after the patched runtime is active.

Browser clients also need bucket CORS. `b2-cors.json` is an S3 `PutBucketCors`
template permitting GET, HEAD and range requests. Its wildcard origin supports
cross-origin redirects that send `Origin: null`; CORS does not grant object
access, and signed URLs remain required. Review the template before applying it.
See [Backblaze's CORS documentation](https://www.backblaze.com/docs/cloud-storage-cross-origin-resource-sharing-rules).

Verify authenticated uploads, redirects and subsequent storage requests in the
client's browser. The protocol fixture does not establish compatibility with
every browser, object store or deployment.
