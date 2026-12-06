# R03 decision · Move fee coordination to the point of spending

**Recommend the local accrual design for the joint R01–R03 integration.** Keep one collateral vault. An ordinary fill debits the trader and credits one of four clearing-owned market fee counters. Insurance’s existing permissionless sweep collects all four counters, applies the carry once and transfers the earned whole atoms in one transaction. The domain cash ledger and market fee lane leave the fill’s account list entirely. Insurance retains exactly the amount it can spend after each committed fill.

The matched native experiment used eight distinct funded traders across three funded maker lanes. The control shared a writer in **28/28** explicit transaction pairs. The candidate had **19/28 pairs with no read/write or write/write conflict**. Of the 21 pairs using different maker lanes, two collided solely on a fee counter. Agave assigned the candidate burst to three workers. All eight signed fills landed. Eight fills against a single maker lane still used one worker, as did the overlapping JIT workloads. These are short scheduling observations on two local banks.

| Proposed change | Problem and scope | Guarantee, added cost and disposition |
|---|---|---|
| Local bounded fee accrual and custody envelope | Every fill formerly wrote both the domain ledger and market fee lane. Change fill metas, fee spending, ledger schema and projections together. | The aggregate fee comes from participant cash at execution. Physical custody remains backed. Four 59-byte accounts per market and 3,860 extra CU at sweep produce 19 independent pairs in this fixture. **Recommend integration.** |
| Multiple funded lanes for one firm | Different traders can share the firm while using economically separate inventories. Existing registrations, roots, margin positions and individual consumption counters suffice. | The native fixture used one signer for two independent registrations. Capital can only be deployed once. Each lane manages its funding and inventory, and the venue approves each registration. **Reuse existing registrations.** Defer multiple same-market lane IDs within one registration and shared cross-lane margin. |
| Risk layout and preparation | Prepared physical pages can conflict or become incomplete at landing. The existing 32-shard layout recorded zero page-only conflicts in the split-lane burst. | Preserve generations, cohort enumeration, atomic membership and the strict winner. The directed page-drift order landed with one more prepared key. **Retain the layout and integrate page coverage into SDK preparation.** Smaller pages or more shards need workload evidence before accepting migration, rent and keeper costs. |
| Speculative nominee writes | Static SVM privileges include the possible JIT winners. Two orders with different winners can both nominate the same lane. | **Retain these dependencies.** Live selection, strict Best and atomicity justify paying the lock cost. Explicit execution and the separately signed BestOfMenu continue to provide their own guarantees. |
| Physical vault partitioning, participant fee scans or shard-local insurance rounding | Each would add transfers, unbounded reads or different immediate spend rights. | **Reject for this cohort.** Local raw fee accumulation with a bounded mandatory fold already achieves the measured improvement. [Counterexamples](01-dependencies-and-invariants.md) |

## Review materials

1. [R03.1 source inventory, local invariants and rejected candidates](01-dependencies-and-invariants.md).
2. [R03.2 signed stateful measurements, correctness and study limitations](02-results.md).
3. [R03.3 unified implementation specification, compatibility and acceptance roadmap](03-unified-implementation.md).
4. [Pinned artifacts, proof scope and reproducible commands](verification.md).

**Decision boundary.** The reported benefits justify a single integrated financial/schema change for review. Keep legacy financial behavior as the control during integration. Require versioned clients and a fresh realm or an explicitly verified migration, requalification of maintenance and durable fills, independent review and intended-loader deployment before activation. Four fee counters and the three-nominee/two-leg routing envelope are initial measured configurations. The next decision is approval of the combined implementation.
