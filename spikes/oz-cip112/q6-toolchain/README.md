# Q6: what the toolchain move costs

Moving the repo from SDK 3.4.11 / Splice 0.6.7 to SDK 3.5.8 / Splice 0.8.3,
the versions OpenZeppelin builds on. `try-bump.sh` makes the move on a
throwaway copy of the repo under `../.deps/q6/` and runs the checks below.

```bash
./try-bump.sh      # needs SDKs 3.4.11 and 3.5.8 installed, git and network
```

## What the run shows

- **The seven Splice V1 interface DARs are byte-identical at 0.6.7 and
  0.8.3**, all still version 1.0.0. They are the only Splice inputs of the
  production DAR, so the Splice half of the move changes nothing that Forge
  compiles against today. 0.8.3 adds the V2 DARs beside them.
- **Forge builds on 3.5.8 with no source change**, and the Daml suite passes
  80 of 80, the same count as on 3.4.11. The only build warning is the
  unused `allocation-request-v1` dependency that 3.4.11 already reports.
- **The consumer smoke test passes**, with its six versioned `--package`
  lines unchanged, because the interface versions did not move.
- **A consumer still on SDK 3.4.11 compiles against the 3.5.8 DAR**, so a
  downstream repository does not have to bump in the same step.

## Files the move touches

| File | Change |
| --- | --- |
| `daml/canton-token-forge/daml.yaml` | `sdk-version`, and the comment above it |
| `daml/canton-token-forge-test/daml.yaml` | `sdk-version` |
| `consumer-smoke/consumer/daml.yaml` | `sdk-version` |
| `versions.env` | `SPLICE_TAG=0.8.3` |
| `.github/workflows/ci.yml`, `release.yml` | `DPM_SDK_VERSION: '3.5.8'` |
| `.github/actions/install-dpm/action.yml` | a `3.5.8)` digest line, `d3f59f7538f6c30f860dcc20a4c1662551284ad63a4f1eb634adb0af803d1596`, and the 3.4.11 comment |
| `CLAUDE.md`, `README.md`, `ARCHITECTURE.md`, `RUNBOOK.md`, `SPEC.md` | eight mentions of 3.4.11 and two of 0.6.7 |

Nothing else needs changing:
- LF target stays 2.1, so the LF checks in both workflows still match.
- `scripts/release-notes.sh` reads the SDK out of `daml.yaml`.
- The registry addresses templates by package name, so the new package id
  never reaches it.

The digest above is the sha256 of
`dpm-3.5.8-linux-amd64.tar.gz` from the URL the action uses, downloaded on
2026-12-01. The same download of 3.4.11 reproduced the recorded digest. The
3.5.8 tarball is 1.1 GB, against 926 MB for 3.4.11.

## Consequences

- **The package id changes** (`20d54824...` on 3.4.11, `c691d875...` on
  3.5.8) under the same name and version `canton-token-forge-0.0.1`. A
  participant that already holds the 3.4.11 package would see two packages
  with one name and version. Whether it accepts that is not checked here; it
  belongs to Q7.
- **The release DAR's sha256 changes**, which the SPDX headers already
  force for the next release.
- **`fetch-dep.sh` took 61 s here** for 0.8.3. The tree it vendors is larger
  because of the V2 packages, and CI caches it.

## Not checked

- `npm run sandbox` and the registry's end-to-end suite on 3.5.8. Per the
  runbook, the sandbox already resolves to a Canton 3.5 patch under SDK
  3.4.11, so the participant version is not expected to move.
- `scripts/build-harness.sh` at Splice 0.8.3. Nothing uses the harness by
  default.
- Which `dpm` binary the 3.5.8 tarball bundles. That matters for Q9's
  `dpm` 1.1.0 requirement, and this sandbox is arm64, so the amd64 binary
  could not be run.
