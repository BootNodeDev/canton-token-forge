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
(cd q4-extras && LANG=C.UTF-8 dpm test)
./q6-toolchain/try-bump.sh             # needs SDK 3.4.11 as well; works on a throwaway copy of the repo
./q7-upgrade/probe.sh                  # needs gh, curl and jq; starts and stops a sandbox per candidate
./q8-licensing/check.sh                # read-only; run after q4-extras and q7-upgrade
./q9-git-deps/probe.sh                 # needs the repo's npm run setup, SDKs 3.4.11 and 3.5.8; fetches dpm 1.1.3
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
- `q4-extras/`: Q4. Forge's preapproved one-step transfer and faucet on
  OpenZeppelin's bodies, reusing the Q2 holding and instruction modules by
  symlink. A receiver-signed preapproval, exercised by the rules contract
  when its id is in the choice context, runs OpenZeppelin's `executeTransfer`
  with the one-step flag set, so a sender-only transfer (and so any V1
  transfer) completes in one step. The faucet sits on a per-instrument
  template and mints through OpenZeppelin's `payReceiver` with the CIP-0112
  mint account as sender. The tests cover V1 and V2 one-step, the two-step
  control, a preapproval for another receiver or instrument, an expired or
  not-yet-valid one, a direct exercise without the rules contract, and the
  faucet's event, cap and off switch.
- `q5-registry/`: Q5. A design sketch only, with no code: how one registry
  service serves OpenZeppelin's default token and Forge on OpenZeppelin as
  two registry instances with separate admin parties, the disclosures each
  endpoint makes per family, and what the V1 and V2 endpoints return for an
  OpenZeppelin instrument.
- `q6-toolchain/`: Q6. A script that moves a throwaway copy of the repo to
  SDK 3.5.8 and Splice 0.8.3, then runs the production build, the Daml
  suite, the consumer smoke test, and a consumer still on SDK 3.4.11
  against the new DAR. Its README lists every file the move touches and
  the digest the install action needs.
- `q7-upgrade/`: Q7. A script that checks six candidate packages against
  the released `canton-token-forge` 0.0.1, with the compiler's upgrade check
  and by uploading each to a sandbox participant that holds 0.0.1: a
  rewrite under the old name, the old package with the new modules beside
  it, the old `Token` extended in place (whose sources are in `inplace/`),
  a new package name, and 0.0.1 rebuilt on SDK 3.5.8. It ends with a
  contract created under 0.0.1 split by OpenZeppelin's body after the
  in-place upgrade.
- `q8-licensing/`: Q8. A paper answer on the notices Forge owes once it
  bundles OpenZeppelin's packages, with a read-only script that prints the
  evidence: the license files and SPDX headers upstream ships, the
  third-party packages inside the Q4 DAR and the released 0.0.1 DAR, and a
  check that the prototypes copy no upstream code in substance.
- `q9-git-deps/`: Q9. A script that swaps the repo's vendored Splice DARs for
  `dpm` git dependencies and checks the outcome: a byte-identical Forge DAR
  and a passing suite on SDK 3.5.8, refusals on SDK 3.4.11 and for the
  structured mapping, the Q1 prototype on Splice 0.8.3 through an alias, and
  a consumer taking Forge's released DAR as a GitHub release asset.
