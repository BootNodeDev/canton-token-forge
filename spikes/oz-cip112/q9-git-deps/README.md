# Q9: git-hosted DAR dependencies instead of vendoring

`probe.sh` rewrites the repo's Splice data-dependencies as `dpm` git lines and
checks each outcome. It needs `../fetch-deps.sh` and the repo's `npm run setup`
run first, SDKs 3.4.11 and 3.5.8, and network. It downloads dpm 1.1.3 itself
(digest-checked) because SDK 3.5.8 bundles dpm 1.0.21.

## Answer

Yes for Splice, once the repo is on SDK 3.5.x and dpm 1.1.0 or later. No for
OpenZeppelin until it publishes built DARs. The `SPLICE_TAG` single knob does
not survive, and `fetch-dep.sh` shrinks but doesn't go away.

## What the probe shows

| Case | Result |
| --- | --- |
| Forge on 3.5.8, seven `git:github.com/canton-network/splice#0.6.7?path=...` lines | DAR byte-identical to the vendored build (package id `c691d875`, as in Q6) |
| Integration suite on those lines | 80 ok, 0 failed |
| `dpm install` at the multi-package root | pins all 14 lines in both packages to `c8d8d97`, the commit `fetch-dep.sh` records for 0.6.7 |
| `dpm build` before `dpm install` | refused, `DAR_NOT_INSTALLED` |
| `dpm update --check` on a tag line | refused, `has no commit pin`; passes once pinned |
| The same pinned lines on SDK 3.4.11 | refused: damlc 3.4.11 reads the line as a file path |
| Structured `git: {url, ref, path}` mapping on 3.5.8 | refused by dpm, `only supported on SDK 3.6 and later` |
| Q1 prototype with all five Splice DARs from tag 0.8.3 through an `@splice` alias | 4 ok; install replaces each alias line with a full line pinned to `8460154` |
| Consumer smoke package on 3.5.8 taking `?release=v0.3.1&asset=canton-token-forge-0.0.1.dar` | builds; the fetched file matches the sha256 in the v0.3.1 release body |
| The same consumer on 3.4.11 | does not build |

Mutations, each turning the named case red: a one-line source shift before
the git build (byte compare), case 2 moved to 3.5.8 and the 3.4.11 consumer
moved to 3.5.8 (both refusals), the holding-v1 line dropped from the Q1
package with the line count adjusted (tests), and a wrong release digest.

## Findings

- **SDK floor is 3.5, not "any".** The docs say the one-liner works on SDKs
  older than 3.6. That's true for 3.5.8 but not 3.4.11. dpm resolves the
  line correctly on both (`dpm resolve` lists the cached path under
  `resolved-data-dependencies`), but the 3.4.11 damlc binary doesn't contain
  that key and opens the raw line as a file. So this depends on the Q6 SDK
  move.
- **dpm 1.1.0 must be installed on its own.** The 3.5.8 SDK manifest pins
  `assistant: 1.0.21`, which is what the install action bootstraps. dpm
  1.0.21 also passes the raw line to damlc. The install action would add a
  second download (the dpm release tarball, about 12 MB, with a published
  checksums file) and a second digest.
- **The structured mapping isn't worth an SDK 3.6 bump.** It holds the same
  information as the one-liner. Its one extra, `main-package-id` beside the
  entry, matters only for release assets (below).
- **The single knob is gone.** Install rewrites every tag, and every `@alias`
  line, to a full line pinned to a commit. After that the Splice version
  lives in 14 lines across the two `daml.yaml` files (7 each). An
  `artifact-locations` alias only shortens the unpinned form, and pinning
  replaces it. A tag bump means editing the refs (or `dpm add dar`) and
  running `dpm install`, and every workflow needs a `dpm install` step
  before building. `dpm update --check` is the natural CI guard against
  unpinned lines.
- **A cold fetch is slower than the sparse clone.** dpm makes a depth-1 full
  checkout of Splice (383 MB working copy, 150 MB `.git`) and caches only
  the named DARs (2 MB). On the same link: 108 s from a tag line, 275 s
  from an already-pinned commit line (the CI case), against 28 s for
  `fetch-dep.sh`'s blobless sparse clone. Caching `~/.dpm/cache/git` in CI
  would hide that.
- **What it removes:** the stable-name symlinks and the `../../deps/...`
  lines in both packages. **What stays:**
  - `scripts/build-harness.sh` builds from the vendored `deps/token-standard`
    and `deps/splice-daml` source.
  - The Token Standard CLI used for conformance work (#43) is built by hand
    from the same vendored source. No tracked script does it.
  - `scripts/release-notes.sh` reads `deps/.splice-commit` for the release
    body. It would read the commit from `daml.yaml` instead.

  So `npm run setup` would no longer be needed for the build and tests, only
  for the harness and the CLI. `consumer-smoke/` doesn't change, since it copies
  the freshly built DAR rather than a published one.
- **OpenZeppelin has no DARs to point at.** At `d0ba606`, the current `main`,
  the only tracked `.dar` files are its `dars/vendor/` copies of Splice's.
  It has no tags and no releases. We'd still build its three packages from
  source, as `../fetch-deps.sh` does. The ask for OpenZeppelin: publish
  `token-cip112-types-v1`, `-utils` and `-v1` as release assets per tag.
  That would give one line per package and the tagged release Q7 already
  wants. The Splice V2 DARs OpenZeppelin vendors can come straight from the
  Splice tag (case 4).
- **Downstream consumers can take Forge's DAR as a release asset** if they're
  on SDK 3.5 or later. Release lines are never pinned to a commit, and the
  one-liner carries no digest, so a replaced asset wouldn't be caught by the
  line itself. Checking whether `main-package-id` (structured mapping, SDK
  3.6) closes that gap was out of reach on 3.5.8.

## Not checked

- An SDK whose bundled dpm is 1.1.0 or later. Moving to one would remove the
  separate dpm download.
- Whether `dpm update --check` notices a replaced release asset.
- The sandbox and e2e path on git dependencies. Those consume the built DAR,
  not the Splice DARs, so no change is expected.
