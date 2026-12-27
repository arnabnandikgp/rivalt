# Phase 2 · Executable financial rules

The goal is to show which instructions can commit, which must refuse and exactly what each commit changes. Work in the Rivalt repository from the schema-7 `local-unified` contract in the [scope manifest](audit/scope.json). Keep the Rust implementation, compiler pin, signed domains, account layouts and default financial write restrictions. The [pilots](pilots/README.md) are evidence about specific programs. They do not discharge any of the [92 handler obligations](audit/handlers.tsv).

## Order and acceptance

The three review groups follow the PR column in the register. A component can have a source proof while its parent instruction is still open. Track such results by function and theorem. Count a handler only after all its branches meet the requirements below.

| Group | Work in dependency order | Required result |
|---|---|---|
| 3 · Financial engine (34) | Begin with cash. Bind decoded accounts to identities, authority, configuration and lifecycle. Establish complete membership and registry reads. Derive price, funding, debt collection, reservations, margin and atomic tick updates. | Every authorized transition accounts for each unit once. Show backing, funded admission, freshness and complete affected sets. Include disallowed operations, full portfolios and exhausted sequence numbers. |
| 4 · Makers and execution (28) | Cover both maker identities, capital, publications and reservations. Authenticate quotes and replies. Derive each explicit and packed fill from signed terms. Verify selection, ties, pages, budget and atomic two-sided commit. | Bound quantity, gross, fees and all-in amounts. Compare only the candidates allowed by the signed policy. BestOfMenu ranges over at most 16 submitted splits. Distinguish budget refusal from infeasibility. A missing winning page must never cause a worse fill. |
| 5 · Insolvency and recovery (30) | Derive exact maintenance and eligibility. Trace exposure resolution, backstops, insurance, ADL, settlement, session holds and resumption. Include the private-only reopening refusal on unified. | Derive each journal entry, preserve source priority, protect unrelated funds and carry unpaid claims forward. Show what progress is possible with no new capital. Never assume an empty settlement pool establishes insolvency. |

For each handler, keep the following evidence together.

1. Pin the profile, wire form and state projection. Specify admission and refusal independently of the executable guard. Identify valid initial states, untrusted inputs, required signers, aliases, generations and all static and dynamic account reads.
2. Prove both directions of acceptance, checked arithmetic, exact outputs, ordered events and unchanged state outside the write set. Model refusal before and after calls, including rollback. Derive the applicable [invariants](../formal/COVERAGE.md) from the operation. Record external program and runtime assumptions separately.
3. Check the Lean kernel, transitive dependencies and statement diff. Exercise successes and refusals against the independent reference and Rust. For complete instructions compare identical signed v1 messages on identical initial banks, including balances, bytes, transfers, errors, events and rollback. Report resource measurements against the [pilot limits](pilots/README.md#acceptance-conditions-fixed-before-execution).
4. Record any discrepancy in [findings](audit/FINDINGS.md) with the smallest reproducer and the original claim. Distinguish an invalid premise, a model error, an implementation difference and a tooling limit. Keep the affected claim open. Escalate economic changes with a numerical example before adopting them.

Phase 3 requires an explicit account of all remaining premises. Compose the source transitions into histories from initialization and prove conditional exits. Separately require independent builds, exact binary and output certificates, discharged read and write bounds, runtime feature alignment and matched native qualification. A blocked certificate leaves that binary unverified. Upstream adoption of a patch is independent of this work.

## First result · Deposit and withdrawal cash arithmetic

[Venue.Custody.plan](Venue/Custody.lean) takes decoded, unsigned 64-bit balances. For withdrawals the input cash is the balance **after** required collections and portfolio admission. Active includes unposted trading fees under schema 7. Posted fees and settlement allocations remain distinct. A move can spend only the participant's own cash. The allocation ceiling is 10¹⁵ atoms. Vault surplus may take the physical balance above that ceiling up to the unsigned word limit.

* `plan_refines` proves equality of the optional result with [Cash.move](../formal/Rivalt/Cash.lean) after widening. This covers every input in both directions, including refusals. It compares no error codes.
* `plan_iff` strengthens that result by fixing each of the two allocations the model combines. `roundTrip` proves backing and arithmetic reversibility. A fresh withdrawal still requires full admission.
* `journal` yields a one-market journal step given matching active and vault balances. It does not establish the completeness of the projection across accounts or markets.

[Replay](audit/cash.py) compares the common cash, active and expected vault outputs or refusal. It uses 3,000 [FV07B inputs](../formal/cases/custody.py) and 13 explicit boundary cases. The [Rust adapter](../crates/financial-core/examples/support/fv07/custody.rs) calls [external_cash](../crates/financial-core/src/settlement.rs) and mirrors the surrounding allocation checks in wider arithmetic. This is sampled correspondence with Rust. The universal result concerns the Lean function and the integer model.

**Next** connect this stage to [cash_transfer](../programs/clearing/src/lib.rs) starting with the deposit path. Authenticate [Cash accounts](../programs/clearing/src/contexts.rs), bind the shard and wallet to the correct owner and mint, verify the transfer and reloaded balances, then prove sequence updates, movement records and rollback. For withdrawal also derive the [collection and margin checks](../programs/clearing/src/execution/withdrawal.rs) across the entire portfolio and the vault signer. Both handlers remain open.
