# Spike: Forge on OpenZeppelin CIP-0112

Throwaway prototypes for #179. Nothing here is part of the build, the test
suites or the released DAR, and this branch is not meant to be merged.

The prototypes pin SDK 3.5.8, OpenZeppelin `canton-contracts` at
`d0ba606` and Splice 0.8.3, unlike the rest of the repo (SDK 3.4.11, Splice
0.6.7). The `daml` CI check asserts that every tracked `daml.yaml` pins the
repo's SDK, so a pull request from this branch would fail it.

## Running

Needs `dpm` with SDK 3.5.8 installed (`dpm install 3.5.8`), `git` and network.

```bash
./fetch-deps.sh                       # clones and builds OpenZeppelin, fetches the Splice V1 holding DAR into .deps/
cd q1-holding && LANG=C.UTF-8 dpm test
```

## Contents

- `q1-holding/`: Q1. A holding template that stores the V2 `HoldingView`,
  delegates to OpenZeppelin's `holdingSplitImpl` through `HoldingOps`, and
  implements V1 `Holding` with Splice's `downcast`. The tests cover a basic
  account, a provider-managed account, two accounts of one owner, and a
  special account.
