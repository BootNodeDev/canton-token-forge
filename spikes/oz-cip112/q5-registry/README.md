# Q5: one registry, two instrument families

A design sketch, not a prototype: nothing here compiles or runs. It answers
#179 Q5 from the Splice 0.8.3 registry OpenAPI specs, OpenZeppelin's
integration guide (Topology) at `d0ba606`, and the registry service on `main`.

The two families:

- **OZ default**: `openzeppelin-token-cip112-v1` unchanged. One `TokenRules`
  per admin, no on-ledger instrument list (any instrument id the admin mints
  exists), V2 interfaces only.
- **Forge on OZ**: Forge's templates rebuilt on OZ types and utils (Q1 to Q4).
  Per-instrument `InstrumentConfig` as the rules contract, V1 and V2
  interfaces on the same contracts, plus preapproval and faucet.

## 1. The two families need two admin parties

Sharing one admin is ruled out by three facts, each enough on its own:

1. **A settlement batch is per admin and runs through one factory.**
   `SettlementFactory_SettleBatch` settles "a batch of allocations for
   instruments with the same instrument admin", and the allocation-v2 spec
   says a registry MUST support every batch of up to 25 legs and 25
   instruments. OZ's settle body consumes `TokenAllocation` funding and
   Forge's would consume Forge's, so a DvP leg pair of one OZ and one Forge
   instrument under the same admin is a batch the spec requires and neither
   factory can settle.
2. **Holdings of one `InstrumentId` would split across two templates.** OZ
   consumes inputs with `consumeByArchive @TokenHolding`, which fails on any
   other template ("holding is not an accepted implementation"). Forge's ops
   pin its own template the same way. The ledger does not stop the admin
   minting instrument `X` in both families, and a wallet that picks holdings
   by instrument id, as the standard tells it to, would then mix them and
   fail. The admin is the only minter in both families, so this is operator
   discipline, not an attack, but nothing enforces it.
3. **`GET /registry/metadata/v1/info` names one `adminId`.** Wallets locate a
   registry per admin party, and the service's config already has a single
   `ADMIN_PARTY`.

So "one registry serving both tokens" is one **service** hosting two
**registry instances**, each with its own admin party, ledger user, template
ids and base path:

```text
https://registry.example/oz/registry/...      admin = oz-admin::...
https://registry.example/forge/registry/...   admin = forge-admin::...
```

The service has no base-path setting today: its routes are mounted at the
spec paths. So this is a config change (a list of instances instead of one
admin), one router per instance mounted under its prefix, and a family switch
in the route handlers, not a new server. Both instances can share one
participant.

## 2. How a request finds its family

Within one instance the family is fixed, so per-instrument selection reduces
to checking the request belongs to this instance:

| Endpoint kind | Key | Check |
| --- | --- | --- |
| Transfer and allocation factories | `choiceArguments.transfer.instrumentId` (each leg's, for the settlement factory) | admin matches the instance; for Forge, an `InstrumentConfig` exists; for OZ, the id is in the instance's configured instrument list |
| Choice contexts (accept, reject, withdraw, cancel) | the contract id in the path | look it up by the instance's **template id**, never by interface |

The template-id lookup is OZ's own rule (Topology: "select pending contracts
by template ... a view filter cannot identify the registry's contracts"), and
it is what the service does today: every lookup is an active-set query on a
configured template id. A contract of the other family, or of any foreign
package, is a 404.

If the two-admin rule is ever dropped, the same table works with the family
picked per row: by an instrument-id-to-family map for factories, and by
trying each family's template id for choice contexts.

## 3. Disclosure rules per family

`R` is the instance's rules contract: OZ `TokenRules`, or Forge's
per-instrument `InstrumentConfig` (the Q4 pick).

| Endpoint | OZ default discloses | Forge on OZ discloses |
| --- | --- | --- |
| transfer factory (V1, V2) | `R` | `R`, plus the receiver's preapproval when one is live (Q4 context key) |
| allocation factory (V1, V2) | `R` | `R` |
| settlement factory (V2) | `R`, plus every allocation's `holdingCids` | same |
| instruction accept / reject | the instruction's `transfer.inputHoldingCids` (locked, admin-held) | same |
| instruction withdraw | nothing: the sender's account parties see their own locked holding | same |
| allocation cancel | the allocation's `holdingCids` | same |
| allocation withdraw | nothing: owner-visible | same |
| allocation execute-transfer (V1 only) | n/a | the allocation's `holdingCids` (today: the escrow alone) |

Choice context data:

- OZ default: empty everywhere. Its accept, reject and settle bodies read no
  context key; `expire-lock` is read only by the admin's own expiry, which is
  not a registry endpoint.
- Forge on OZ: the preapproval key on the factory (Q4), and the rules id
  under a documented key on accept and settle if Forge keeps any
  delivery-time policy (OZ's "Policy at delivery" pattern). Forge has no such
  policy today, so this stays empty unless one is added.

Two deltas from today's service: Forge discloses one escrow `LockedToken` per
instruction, OZ discloses the locked input holdings themselves (possibly
several), and withdraw needs no disclosure on OZ, where Forge discloses the
escrow today.

**Gap to raise with OZ.** The Topology section says to serve funding "only
to that contract's receiver account parties or settlement executors". None
of the Splice registry specs (metadata-v1, transfer-instruction-v2,
allocation-v2, allocation-instruction-v2) defines a security scheme, so the
service never learns who is calling. The only scope it can enforce is
knowledge of the pending contract's id, which only the contract's
stakeholders and witnesses see. Forge's registry works the same way today.
The integration guide should either say so, or name the authentication a
registry is expected to add.

## 4. What each endpoint returns for an OZ default instrument

**Metadata (`token-metadata-v1`, shared by V1 and V2):**

- `/info`: the OZ admin, `supportedApis` for the registry-wide APIs only.
- `/instruments`, `/instruments/{id}`: OZ keeps no name, symbol or decimals
  on-ledger and no list of instruments, so all of it comes from the
  instance's config. `supportedApis` per instrument is the switch wallets
  read:

  ```json
  {
    "splice-api-token-metadata-v1": 1,
    "splice-api-token-holding-v2": 1,
    "splice-api-token-transfer-instruction-v2": 1,
    "splice-api-token-allocation-v2": 1,
    "splice-api-token-allocation-instruction-v2": 1
  }
  ```

  with no V1 entry. The values copy the service's convention for its V1
  entries (all `1`, against packages at version 1.0.0); the V2 packages in
  Splice 0.8.3 are also at 1.0.0. `totalSupply` is computable (the admin signs every
  holding, so its active `TokenHolding` set is complete) but costs a full
  scan per instrument; omit it or cache it. `accountInputFieldsToShow`:
  `["provider", "accountId"]`, since OZ supports non-basic accounts.
  `paused`: always false (no pause in the default package). The service
  vendors metadata-v1 1.0.0, which has none of these last three fields;
  serving them means moving to the 1.2.0 spec.

**V1 endpoints (`transfer-instruction-v1`, `allocation-instruction-v1`,
`allocation-v1`):** 404 for every OZ instrument and contract. `TokenRules`
implements no V1 factory and the OZ templates implement no V1 interface, so
there is no factory id to return. Since the OZ instance hosts only OZ, it
simply does not mount the V1 specs, and its `/info` does not list them.

**V2 endpoints:**

| Endpoint | 200 body |
| --- | --- |
| `transfer-instruction/v2/transfer-factory` | `factoryId` = `TokenRules`; `transferKind` = `self` when the receiver account equals the sender's, `direct` when `actors` cover the receiver's account parties (OZ then completes in one step), else `offer`; context: empty data, `TokenRules` disclosed |
| `transfer-instruction/v2/{id}/choice-contexts/accept`, `reject` | empty data, `inputHoldingCids` disclosed |
| `.../withdraw` | empty data, nothing disclosed |
| `allocation-instruction/v2/allocation-factory` | `factoryId` = `TokenRules`, empty data, `TokenRules` disclosed |
| `allocation-instruction/v2/{id}/choice-contexts/accept`, `withdraw` | always 404: OZ allocation is synchronous (`AllocationInstructionResult_Completed`), so no pending allocation instruction ever exists |
| `allocation/v2/settlement-factory` | `factoryId` = `TokenRules`; 400 if any leg's admin is not this instance's; `TokenRules` and every allocation's `holdingCids` disclosed |
| `allocations/v2/{id}/choice-contexts/cancel` | empty data, `holdingCids` disclosed |
| `allocations/v2/{id}/choice-contexts/withdraw` | empty data, nothing disclosed |

V2 has no `execute-transfer` context: settlement goes through the
settlement factory.

For comparison, the Forge instance serves all four V1 specs as today (new
template ids, accept/reject now disclosing the locked inputs) and the same
V2 set as above, with `R` = `InstrumentConfig` and `transferKind = direct`
when a preapproval is live.

## 5. Service work this implies

- Config: a list of instances (admin party, ledger user, base path, family,
  template ids, and for OZ the instrument metadata list).
- Vendor the four V2 specs and metadata-v1 1.2.0; mount per instance by
  family.
- Payload readers for OZ's `TransferInstructionState`, `AllocationState` and
  `TokenRules`; today's four payload shapes are Forge's.
- A transferKind rule from `actors` and the receiver's account parties.
- The settlement factory, which Forge's service has no equivalent of.
- The boot checks (admin party, template ids) per instance.
