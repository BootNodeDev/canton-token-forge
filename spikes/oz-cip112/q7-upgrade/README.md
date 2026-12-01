# Q7: upgrade or new package name

Can Forge rebuilt on OpenZeppelin be an SCU upgrade of the released
`canton-token-forge` 0.0.1, or does it need a new package name?

`probe.sh` answers it against the DAR attached to the `v0.3.1` release
(package id `20d54824`, built on SDK 3.4.11 from source identical to the
current `daml/canton-token-forge`). It builds six candidate packages on SDK
3.5.8 under `.deps/q7/`, runs the compiler's upgrade check (`upgrades:` in
`daml.yaml`) against that DAR, then uploads each to a fresh sandbox
participant that already holds it. It ends with a live run of the in-place
candidate against a contract created under 0.0.1.

```bash
../fetch-deps.sh
./probe.sh
```

## Candidates

| Candidate | What it is | Compiler | Participant |
| --- | --- | --- | --- |
| A, rewrite | The Q4 modules (OpenZeppelin-based holding, rules, instruction, preapproval, faucet) as `canton-token-forge` 1.0.0, without the 0.0.1 modules | refused: `Module Canton.TokenForge.Instruction appears in package that is being upgraded, but does not appear in this package` | 400 `NOT_VALID_UPGRADE_PACKAGE` (same reason, built without the check) |
| B, keep and add | Every 0.0.1 module unchanged, the Q4 modules beside them, 1.0.0 | built | 200 |
| C, in place | 0.0.1 with `Token` extended so OpenZeppelin's bodies run on it, 1.0.0 | refused: `Implementation of interface Holding by template Token is defined in this package, but not in the package that is being upgraded` | 200 |
| C with flag | C plus `-Wno-template-has-new-interface-instance` | built, 2 scenarios ok | 200 |
| D, new name | A's modules as `canton-token-forge-cip112` 0.1.0 | built (no relation to check) | 200 |
| E, same version | 0.0.1 unchanged, rebuilt on SDK 3.5.8, still 0.0.1 | built | 400 `KNOWN_PACKAGE_VERSION`: `Tried to vet two packages with the same name and version` |

The two refusals from the participant are the controls: it does validate, so
the 200s mean something.

## The in-place candidate

`inplace/Token.daml` replaces 0.0.1's `Token` module. The template keeps its
five fields and gains three optional trailing ones (`accountProvider`,
`accountId`, `lock`), the only kind of field an upgrade may add. It gains the
V2 `Holding` instance, derives its V1 view with Splice's `downcast`, adds a
`Token_Split` choice that runs OpenZeppelin's `holdingSplitImpl`, and
`tokenOps` hands OpenZeppelin a `createHolding` that maps a V2 view back onto
the flat fields. Forge's spend paths get a lock check, because 0.0.1 kept
locked funds in `LockedToken` and never looked for one; that check is not
exercised by a test here.

`inplace/InPlaceTest.daml` has two scenarios, each turned red by its own
mutation: a Token built the way 0.0.1 builds one still reports exactly
0.0.1's V1 view (red when `mkToken` stores a non-empty account id), and
OpenZeppelin's split on a provider-managed account keeps the account and
upcasts back to its V2 view (red when `tokenFromView` drops the provider, and
when the V1 view goes back to 0.0.1's literal instead of `downcast`).

Live, on a participant holding both versions:

```
created under package 20d54824
upload 1.0.0 (in place): HTTP 200
{"package":"b7f91d67","event":"archived","amount":null}
{"package":"b7f91d67","event":"created","amount":"4.0000000000"}
{"package":"b7f91d67","event":"created","amount":"6.0000000000"}
```

A contract created under 0.0.1 is split by OpenZeppelin's body under 1.0.0,
with only the owner acting; the admin's signature comes from the old
contract.

## Findings

- **A rebuild written from scratch cannot keep the name as an upgrade.** SCU
  never lets a module, template or choice disappear, so any 1.0.0 under
  `canton-token-forge` has to carry the whole 0.0.1 package: `LockedToken`,
  the 0.0.1 `TokenTransferInstruction`, `TokenAllocation`,
  `TokenTransferPreapproval` and `InstrumentConfig`, with every choice.
- **Both ways that keep the name work, and both keep the old engine.** B
  ships two token families in one package. C reuses `Token` and nothing else
  from 0.0.1: OpenZeppelin's instruction, allocation and rules are new
  templates anyway, and `Token` ends up serving two locking models (the
  `lock` field and `LockedToken`). C also needs the warning flag, which the
  Amulet precedent did without because it never set `upgrades:`.
- **What keeping the name buys is the 0.0.1 contracts, and there are none
  worth keeping.** Forge is pre-release with no users.
- **The version has to move in any case.** E shows the SDK move alone changes
  the package id (`20d54824` to `c691d875`, as Q6 found), and a participant
  refuses a second package under the same name and version.
- **A name reused WITHOUT the upgrade relation only works where 0.0.1 was
  never vetted.** A participant that holds 0.0.1 refuses the incompatible
  1.0.0 (candidate A). That includes any LocalNet or DevNet node a downstream
  user already loaded our DAR onto.
- **A new name works everywhere and coexists with 0.0.1** (candidate D). Its
  cost is outside Daml: the registry takes template ids from configuration
  (`#canton-token-forge:...`), so the defaults in
  `scripts/registry-install-smoke.sh`, `RUNBOOK.md`, `README.md`, the
  consumer smoke package and the release asset name change. The registry's
  payload readers change anyway, because the templates are new (Q5).
- **The new package's own lineage is tied to OpenZeppelin's types package.**
  The Q2 and Q4 templates store `RegistryConfig` and
  `TransferInstructionState` from `openzeppelin-token-cip112-types-v1`. A
  later Forge upgrade can only take an OpenZeppelin types change that is
  itself a valid upgrade, and OpenZeppelin is still landing breaking changes.
  Depend on a tagged OpenZeppelin release before cutting Forge 1.0.

## Recommendation

A new package name, starting at 0.1.0, with 0.0.1 left as the last
release of `canton-token-forge`. Keeping the name only works by shipping the
0.0.1 engine forever (B or C) to preserve contracts nobody holds.
