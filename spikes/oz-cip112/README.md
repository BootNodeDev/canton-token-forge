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
./fetch-deps.sh                       # clones and builds OpenZeppelin, fetches the Splice V1 DARs into .deps/
(cd q1-holding && LANG=C.UTF-8 dpm test)
(cd q2-transfer && LANG=C.UTF-8 dpm test)
(cd q3-events && LANG=C.UTF-8 dpm test)     # also re-runs the Q2 tests, see below
```

## Contents

- `q1-holding/`: Q1. A holding template that stores the V2 `HoldingView`,
  delegates to OpenZeppelin's `holdingSplitImpl` through `HoldingOps`, and
  implements V1 `Holding` with Splice's `downcast`. The tests cover a basic
  account, a provider-managed account, two accounts of one owner, and a
  special account.
- `q2-transfer/`: Q2. A rules contract with both transfer factories and a
  transfer instruction with both interfaces, all delegating to
  OpenZeppelin's transfer bodies. V1 goes through Splice's
  `...V1...DefaultImplUsingV2` adapters. The V1 instruction choices are
  consuming and OpenZeppelin's bodies archive the instruction themselves, so
  the V1 path hands them a transient copy; the `Direct` wiring is kept to
  show the failure. The tests cover V1 accept, reject and withdraw, another
  account of the same owner, a provider-managed account, the missing V1
  one-step path, and a V1 accept of a mint offer.
- `q3-events/`: Q3. Checks that the V1 flows of the Q2 prototype feed
  OpenZeppelin's V2 `EventLog`: in every V1 transaction, each holding
  created is the output of exactly one `EventLog_HoldingsChange` and each
  holding archived is the input of exactly one. It also runs one transfer
  through V1 and one through V2 and compares their events. The Q2 modules
  are symlinked in because the Q2 DAR did not expose its test module to
  this package, as a data-dependency or as a dependency, so `dpm test` here
  runs the Q2 tests too.
