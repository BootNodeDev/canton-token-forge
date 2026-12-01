# Q8: what we owe on licensing

A paper answer backed by `check.sh`, which prints the evidence: the license
files and SPDX headers OpenZeppelin ships at `d0ba606`, what Splice 0.8.3
ships at its root, the third-party packages inside a Forge-on-OpenZeppelin
DAR and inside the released 0.0.1 DAR, and how much prototype code is copied
from upstream. This is an engineering reading of the license texts, not legal
advice.

## Facts

1. **Forge is MIT today.** `LICENSE` on `main` is MIT. The BUSL-1.1 relicense
   is PR #176, still open. Everything below holds under either license; the
   last section covers what BUSL adds.
2. **Forge on OpenZeppelin is a dependency, not a fork.** No prototype copies
   upstream code in substance: at most 5 lines per module match an
   OpenZeppelin or Splice line verbatim, and every match is an interface
   method binding (`transferFactory_transferImpl = ...DefaultImplUsingV2`) or
   a `signatory`/`controller` line the interface dictates. Pasting 41 lines of
   OpenZeppelin's `Utils/Transfer.daml` into a prototype moves its count from
   0/59 to 11/100, so the check does see copying.
3. **The Forge DAR redistributes third-party code in compiled form.** A DAR
   bundles the compiled Daml-LF of every dependency. The Q4 prototype's DAR
   carries OpenZeppelin's three packages and thirteen Splice packages (V1 and
   V2 APIs plus `splice-token-standard-utils-2.0.0`). The released 0.0.1 DAR
   already carries six Splice V1 API packages. Neither has a license or notice
   entry, and the DAR format has no slot for one.
4. **OpenZeppelin's licensing** (root `README.md` License section and each
   token package's README):
   - Root `LICENSE` is MIT, Copyright (c) 2026 OpenZeppelin; files without an
     SPDX header fall under it (9 of the 14 token package modules).
   - Five modules are `MIT AND Apache-2.0` and carry Digital Asset's 2024
     copyright line plus "Contains code from Splice, modified by
     OpenZeppelin": `Utils.Holding`, `Utils.Transfer`, `Utils.Allocation`
     (from TestTokenV2 and `splice-token-standard-utils`), `V1.Holding` and
     `V1.Registry` (from TestTokenV2).
   - The Apache text is in `LICENSES/Apache-2.0.txt`. There is no `NOTICE`.
   - The vendored Splice DARs are Apache-2.0.
5. **Splice ships no `NOTICE` file** at tag 0.8.3 (commit `8460154`), only the
   Apache `LICENSE`. So Apache section 4(d) (carry the NOTICE file) asks
   nothing of us.

## What we must carry

Whether Forge depends on OpenZeppelin's `types` and `utils` only, or also on
`token-cip112-v1`, the list is the same, because both `utils` and `v1` hold
Splice-derived modules:

1. **OpenZeppelin's MIT notice**: "Copyright (c) 2026 OpenZeppelin" and the MIT
   permission text, with every copy of the DAR (MIT: "all copies or
   substantial portions", compiled form included).
2. **The Apache License 2.0 text**, with every copy of the DAR (Apache 4(a)),
   for the Splice packages and for the Splice-derived parts of OpenZeppelin's.
3. **Digital Asset's copyright notice** ("Copyright (c) 2024 Digital Asset
   (Switzerland) GmbH and/or its affiliates") as the attribution for that
   Apache code (Apache 4(c) applies to source, but listing it costs nothing and
   keeps the notice set complete for the compiled form).
4. **Nothing for 4(b) or 4(d)** while we only depend: we modify no Apache file
   (OpenZeppelin already marked its own changes), and neither upstream has a
   NOTICE.

Since a DAR cannot hold these, they travel beside it:

- a `THIRD_PARTY_NOTICES.md` at the repo root listing each bundled package,
  its license and copyright line, plus a `LICENSES/` directory holding the MIT
  and Apache texts (the layout OpenZeppelin uses);
- the same notices file attached as a release asset next to the DAR, and
  linked from the release body that `scripts/release-notes.sh` generates.

**This gap already exists today.** Every release since v0.1.0 has shipped six
Apache-2.0 Splice packages inside the DAR with no Apache text in the repo or
the release. It is a third attribution item next to the two open on #176 (the
Amulet-derived `tokenTransferTxMeta` and the Apache OpenAPI specs in the npm
package), and the same notices file fixes all three. OpenZeppelin widens the
list; it does not create the obligation.

## If we fork OpenZeppelin code

Not needed by Q1 to Q4, but it is the fallback if OpenZeppelin declines the
asks from Q2 (a body without the archive) or Q4 (splitting
`executeTransfer`). A copied module would:

- keep both copyright lines and the `MIT AND Apache-2.0` identifier;
- add a "modified by BootNode" line (Apache 4(b), for the Splice-derived
  parts);
- add our own copyright and license on top, so its header reads
  `MIT AND Apache-2.0 AND <Forge's license>`.

Under MIT the extra identifier adds nothing, so a fork costs only the header
and a notices entry.

## What BUSL-1.1 adds (only if #176 merges)

Nothing blocks it: MIT and Apache-2.0 both allow shipping their code inside a
work under other terms. Three things change:

1. **BUSL covers only BootNode's code.** The `LICENSE` and the README must say
   "BUSL-1.1 except the third-party components listed in
   `THIRD_PARTY_NOTICES.md`", and recipients keep their MIT and Apache rights
   to those components. Today #176's `LICENSE` makes no such carve-out.
2. **The Change License works only through "or later".** BUSL's Change
   License in #176 is GPL v2.0 or later. Apache-2.0 is incompatible with
   GPLv2 but compatible with GPLv3, so after the Change Date the combined work
   is redistributable only under GPLv3 or later. Fine as written; it would
   break if anyone narrowed it to "GPL v2.0 only".
3. **Not a licensing duty, but worth weighing:** shipping a source-available
   product on top of OpenZeppelin's open library is allowed by MIT, and is
   still a conversation to have with them before the switch, not after.

## Naming

Neither license grants trademark rights (Apache section 6). The new package
name must not start with `openzeppelin-`; the placeholder
`canton-token-forge-cip112` from Q7 is fine. Naming OpenZeppelin's packages
in docs and deploying `openzeppelin-token-cip112-v1` unchanged as the
registry's default token is plain reference.
