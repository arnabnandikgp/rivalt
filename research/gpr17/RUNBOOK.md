# GPR17 runbook

[Plan](README.md) · [Economic model and controls](ECONOMICS.md) · [Scoring and closeout](DECISION.md)

The [manifest](manifest.json) specifies matched tasks. Each row of `matrix.py --csv` is a battery with the inner requirements below. Every arm in the order column owes one report for that task. A task can contain multiple transactions, replays, fork schedules or measurements. The manifest contains no results.

## 0 · Freeze the comparison

Use a separate experimental worktree and synthetic local banks. Pin the [GPR16 parent](https://github.com/arnabnandikgp/rivalt/tree/739df86b07d8c85cab593e2c75fb6292f667d04d), release reference `64f0fd006ca36bb061c2e57f767dbcc03b0a4b0a`, local-unified schema 7, signed V1, SBF tools v1.52 arch v0 and the same instrumented Agave 4.2.2 build as [GPR16](../gpr16/EVIDENCE.md). Check inputs, loaded program dumps and runtime limits. Use the existing [validation matrix](../../docs/operations/validation.md), pinned tools and a fresh database. Record enabled profiles and guards. No paid, deployed or external order flow.

1. Reproduce GPR16's ADL control and both payment schedules with [its commands](../gpr16/EVIDENCE.md). Require normalized state equality, matching error classes and explained cost differences. Preserve its original stopping point for the fixture comparison. Extend the actual A branch separately through every permitted subsequent transition. A hold is an observed outcome.
2. Inventory every writer and reader in the [integration table](../gpr15/INTEGRATION.md). Include maker capital, pending flat debt, active and retired receipts, insurance refunds, cross sessions and fee destinations. Map each to a gate, bound and trace. One measured omission invalidates a completeness claim.
3. Allow development on four seeds only. Generate deterministic external tapes using integer arithmetic and independent streams named by edition, case, book, seed and purpose. Persist original inputs, actor ordering and tick rounding. Use the same exogenous prices, funding reports, account resources, order intents, willing routes and keeper windows for each arm. Rebuild signatures and account addresses for the actual arm. Record every refusal.
4. Before the first scored run, freeze generator source, all tapes and expected fixture classes, exact oracle, binaries, arm capabilities, consent assumptions, clock profile, retry limits, offered rates, evidence schema, evaluator and manifest. Publish the compact digest list on the research branch. Confirmatory seed IDs are public and held out by process. No claim of blinding. No selection by which control succeeds.
5. Preflight disk and time using an unscored 100-row bank. Bound space for raw receipts, ledgers and database snapshots. Checkpoint by task ID and retain raw evidence outside tracked files. Never delete old research to make room. A fresh run can use an independent local storage volume. Never conflate missing capacity with a completed task.

Classify every branch before scoring as reachable and serviceable, deliberately held, or outside the pinned control’s representation. For example A cannot start with a GPR receipt. Replay the nearest valid matched prehistory in A and record the exact divergence instead of injecting one. Document why any unsupported case is structurally absent. A challenger cannot use this exemption to drop a required feature.

## 1 · Exact model, small witnesses and proofs

Create a separate reference implementation using rational arithmetic plus explicit fixed-point rounding alongside [P01](../../tests/reference/ledger.py). Replay by trade, quantity slice, owner, obligation and generation. No shared pricing, selection of expected winners, entitlement, risk or journal helpers with the candidate. Run an uncompressed exhaustive search for all legal receiver assignments and lot matches on up to six active positions of at most two lots per side per position. Include zero receiver and no eligible opposite. For each small adversarial configuration distinguish an impossible allocation from a poor greedy choice. Save the smallest failing ledger.

| Vector | Mandatory witness and negative control |
|---|---|
| rebound | D at 67 and 79.0115. Repeat both signs and immediately below, at and above exact maintenance. |
| true_second | Independent X/Y pair from the [anchors](ECONOMICS.md). Permute payment of B before, during and after G2 where authorized. |
| protected_flat | Earlier fully funded flat 20, later deficit 9. No appropriation or reopening of a paid right. |
| partial_flip | Three lots and five internal units. Compare closing two at once, one then one and a reversal. |
| two_vintages | Same q and total right, different attachments. Close the older lot, vary funding and consume one right. |
| old_vs_new | One atom of debt on the old lot, then on an added lot, another isolated source and a fee. Only the first qualifies. |
| owner_split | Two one-unit claims, third owner one, budget two. One owner holds both first claims. Vary posting destination and split registration. |
| fractional | Two cross debts of 0.4 and 0.5 atom, one whole cash atom. Test subatom dust at payout and the next cut. |
| reserve_peer | An order occupies the last available atom, a peer needs it too. Cancel only with authority. Include stale order after resumption. |
| cross_shock | Shared cash 100, BTC loss 80, ETH claim 60, maintenance 75. A final reduction to 50 changes surplus from +5 to −5 when the claim is eligible for normal portfolio maintenance. Also test restricted rights separately and a temporary hold alone. |
| funded_first | Fully drawable, capped, partially drawable and empty insurance crossed with an accepting, full or exiting receiver. Exhausted pool alone must be harmless. |
| no_exit | A profitable offset is unavailable, a surviving maker is short of maintenance or an indispensable page is absent. Keep a scoped hold, then supply the missing prerequisite on a separate fork. |
| flat_debt | Net quantity zero with a verified deficit. Include a flat gain, full-equity receipt, prior principal and refund. No forced base. |
| exposure_only | Matched exposure required but fully funded cash loss. Include one distressed lot and three distinct eligible one-lot opponents. No gratuitous impairment. |

Use five bounded Kani suites on the candidate's pure transitions. Cover a successful branch and the refusal boundary in each. Use two owners, up to three lots, two generations, amounts 0–15 internal units, signed price or funding deltas −8 to 7 where meaningful. Add directed full-width integer edge tests. Record actual widths, unwind, preconditions, covers and timeouts. A smaller proof must be described as smaller.

* **accounting** checks reserve partition, gross loss, proportional floor, dust, refund and named journal deltas.
* **rights** checks reduction, additions, attribution, consumption and redemption exactly once.
* **membership** checks unique coverage and complete seal over a small directory, including a flat creditor.
* **risk** checks effective equity, long and short tick floor, boundary equality, cross dependencies and exact checks after candidate discovery.
* **progress** checks two interrupted pages, atomic commitment, retry, retirement and prior-right preservation. Separately derive a finite work bound. A bounded proof cannot establish keeper availability.

Run the 14 vector batteries through LiteSVM from matched pre-states with actual instruction permissions. Compare successful writes to the oracle and all writable data after a refused transfer, missing input or failed second leg. Record payer fees separately. Include stale revisions, duplicate calls, wrong claimant and repeated generation under the existing functional validation fixtures.

## 2 · Economic comparison

Each scored arm receives 12 paths × two books × 64 seeds. Development uses seeds 100–103. Score seeds 17000–17063 once. Each seed is a matched block across families. The control F is diagnostic. Every tape lasts 240 numbered turns plus 240 service turns. Use one funding interval per 60 turns with identical trusted depth input. Set initial mark 100. Values below are oracle knots at turns 0, 40, 80, 120, 160, 200 and 240. Interpolate linearly in integer ticks, rounding down. A gap jumps on the knot. Hold the final price during service. Continue adverse inputs on the original clock through any restriction. No new rescue funds during the scored window.

| Path | Knots | Additional requirement |
|---|---|---|
| drop | 100 94 85 73 60 49 40 | Staged one-sided exhaustion |
| squeeze | 100 108 120 137 155 177 200 | Reverse the distressed side |
| reversal | 100 83 61 80 106 100 95 | Old profits followed by a sharp loss |
| oscillation | 100 70 115 62 120 58 105 | Repeated changes of side |
| stair | 100 88 88 73 73 60 60 | Later event before payment |
| gap | 100 100 55 55 128 128 90 | Discontinuous marks and late discovery |
| funding_flip | 100 94 83 73 78 91 95 | Alternate capped funding signs and an uncovered interval |
| clustered | 100 96 82 71 69 65 64 | At least half of active positions in one mixed health cell |
| flat_heavy | 100 112 80 72 87 79 69 | Half the owners have flat claims or obligations |
| maker_shortfall | 100 112 121 145 135 125 120 | Active short maker and separately funded peer |
| cross_contagion | 100 90 65 62 78 80 88 | Second mark 100 100 97 90 75 72 70. Include an unaffected isolated control. |
| thin_depth | 100 88 74 62 72 85 79 | Withdraw 75% of willing depth before the second knot after initialization |

Use 512 primary account records per book, plus required counterparties and peers itemized separately. Isolated uses distinct wallets and a second unrelated market. Mixed uses 25% multi-market participants, including flat dependencies and shared owners. Generate matched historical trades at varied entries around 100 with both signs, one to four lots, four funded maker lanes, staggered opening times, positive and negative funding checkpoints, available cash between minimum admission and three times minimum, and accrued obligations. Build executable prehistories from valid deposits and orders. Use a deterministic fixed seed permutation for assignment. Include both a seeded permutation of linked wallets and their merged economic-owner mapping. For each family include a report on how many eligible claims leave before the gate, how many remain locked and the effect on payment incidence. Keep quote and depth inputs independent of a candidate's outcome.

Cross the 64 seeds exactly once per path and book with the 4 × 4 × 4 grid of insurance capital, backstop lot capacity and operating conditions. Use index i = seed − 17000. Choose insurance by i mod 4, lot capacity by floor(i/4) mod 4, conditions by floor(i/16). Levels are 0, 25, 50 and 100% of a fixed no-intervention first-shock debt and lot benchmark computed before any arm. Floor to actual transferable amounts. Zero benchmark is a zero-resource case. The four conditions are normal service, delayed keeper by eight turns, half depth and a late reservation plus 25% inactive claimants. Apply all scheduled changes equally. Retain all benign and fully covered cases.

At each turn process scheduled inputs, then keeper observation and permitted work, then one fixed-size eligible trade probe and the precommitted user tape. Keep the priority and deterministic tie break identical. Use one frozen, common service budget in accounts, CU and slots per turn derived from the unscored control configuration. Additionally replay with unlimited instant application to isolate the economic rule. Report accepted and missed intents and closed or repriced hedges. Score the real scheduled trajectory and the matched instantaneous cut separately. Do not force outcomes back into sync.

### Directed sweeps

For each named battery vary one axis from the first applicable control, include all listed boundary values and record the full subcase list before scoring.

| Battery | Required contrasts |
|---|---|
| capital | All 16 cash/lot combinations, sufficient but inaccessible draw, receiver stress, multiple competing receivers, partial draws on/off, new capital arriving after a hold |
| orders | 0, 1, 16 and 32 packed orders per position, both sides full, expiry, amendment, cancellation and owner offline |
| portfolio | 1, 2, 4, 8 and 16 occupied markets, affected flat claim, conflicting peer, unrelated BTC activity during ETH default |
| lots | 1, 2, 3 and 32 lots, flip, partial release, shared age, short and long, amount exactly one unit either side of a price boundary |
| census | Flat creditors, principal plus gain, receipt refunds, duplicated or missing row, delayed writer, stale generation and 0%, 1%, 25%, 100% heterogeneous exceptions |
| timing | Payment before gate versus after gate, early/late after seal, 0%, 25%, 100% eventual claimants, shock during each phase, mark and funding drift |
| makers | Flat, profitable, underwater and retiring lane, own and outside synthetic hedge, no consent versus committed capacity, independent lane and shared quote |
| history | 1, 2, 4, 5, 16 and 32 cuts. Leave the oldest owner inactive, vary partial closes, same-side additions, reversals and reused pages |

Replay the original [144 valuation grid](../gpr15/MODELS.md) in the census battery. Report how many of the 70 weak survivors change classification under enforceable backing. Count newly eligible, still weak, insufficient opposite lots and unsupported cases separately. Include full-capital controls and all historical failures. No incidence estimates.

## 3 · Real clearing and service

Use actual token custody, quote publication, JIT selection, funding, fee allocation, orders, insurance, risk pages and execution records in a disposable integrated build. A synthetic journal by itself cannot pass. Use the original programs for A. Keep candidate images outside release paths and regenerate experimental clients separately. For the eight RPC batteries use signed Surfpool RPC and WebSocket flows with a fresh PostgreSQL projection. For the six operations batteries use signed native Agave with scheduler traces and complete finalized block replay.

* **RPC** runs rebound, true second loss, packed orders, active maker default, portfolio, withdrawal, reconnect and no exit. Exercise two competing nominees, split fill, exact margin before and after collection, first ordinary post-cut fill, independent discovery, owner/delegate redemption, actual token account withdrawal and vault reconciliation. Rebuild SQL from nothing, reconnect one block behind, require refusal at the stale fence and compare a second replay. At every step compare all affected accounts to the independent model. Include positive unrelated BTC trades and withdrawals during ETH holds.
* **Interrupted** kills the keeper after observation, signed persistence, send, apply, receipt and before retirement. Reconcile the original signature on the same genesis before retry. Use two competing keepers and four independent fee payers. **Unstable** changes marks for 20 revisions, crosses a funding boundary and then provides stable inputs. **Exhausted** withholds a required account or all receiver capacity, measures the hold for 600 slots and restores availability on a fork. No inference of global exhaustion from a single failed route.
* **Retirement** runs 32 cuts, forces slot reuse and isolates the slowest page. Require useful progress with zero voluntary claimants. **Same owner** repeats partial close and mixed-vintage cases across destinations, subaccounts and maker mandates. **Hedge** tracks synthetic outside trades and adverse liquidity responses. No real external orders.

For G, budget at most four pending decisions per market and four applications per touched position before access, with a permissionless bounded route for the coldest record. A fifth decision may wait only for retirement work, never a user signature. Preserve vested rights independently of that ring. For both P and G, bound live lot attribution and account growth before entry. No loss of old rights or refusal of a risk-reducing exit at a capacity limit. A proposal that silently disables additions, maker participation or a valid ordinary order to pass is ineligible.

## 4 · Native scale and normal service

Use the instrumented Agave scheduler and a separate local genesis per arm and repeat. Use the six permutations of A/P/G, once each at every cell, to rotate run order. Separate preloaded storage and first allocation measurements. Pin machine, worker count, payer count, fees, compute settings, accounts, freshness and offered rates. Create positions through valid transitions. A verified loader can diagnose cost but cannot replace the required integrated 10,000-position trial.

Each native cell requires 100, 1,000 and **10,000 actual open primary positions**, plus separately counted flat claims, makers and cross peers. Vary entries, side, cash, basis, lots, checkpoints, age, eligibility and orders. Report distinct financial tuples, concentration, active owners, OI and counts. At least 90% of primary tuples must differ on economic fields excluding identity, slot and age. Scale total exposure and resources together. Repeat the 100 and 1,000 trials with matched total OI and deficit as a secondary control.

| Cell | Required combined stress |
|---|---|
| dispersion | Both sides, sparse pages, 10% live orders, 25% partial insurance and 50% receiving lots |
| one_cell | At least half the book in a mixed boundary cell, no drawable insurance, multiple willing and capped receivers, fully occupied order pages on a subset |
| moving_overlap | Real repricing, reservation changes, one uncovered and one covered funding epoch, a second independent loss while G1 payments are outstanding, four keepers, oldest page idle |
| mixed_margin | 25% cross including 16-leg examples, affected flat claims, nonflat maker and backstop, 25% willing depth removed, unaffected BTC activity |

Construct serviceable cases by independent feasibility witness before running any arm. Include at least one actual residual impairment, a genuine receiver transfer and a first successful ordinary trade in every serviceable P/G cell. Use actual two-sided authorization. Also fork each cell into an intentionally unserviceable case, prove scoped containment and retry when prerequisites return. Hold designation cannot be assigned retrospectively. For overlap inject G2 at the same scheduled offset for all arms plus a diagnostic fork just before G1's last physical application. A new event must see effective prior rights even on an untouched page.

Normal service uses the 10,000-position market. Six workloads cover explicit disjoint one-maker lanes, Strict Best with three candidates and two-leg fills, mixed menu with a binding producer, packed order place/cancel/fill, deposit/settlement/withdrawal, and interleaved independent-market activity. Include same-nominee contention as a control. Run cold, warm and first touch after recovery separately. Use 40% and 85% of the sustainable A rate fixed on development data for each workload. Calibrate by doubling offered rate until drops exceed 1% or backlog grows across three equal windows, then bisect five times. Use the last passing rate. For each repeat warm for 30 seconds and measure at least 120 seconds and 1,000 offered operations per class with identical intent and arrival schedules. Account for failed and late submissions. No throughput inference from simulation or unit-test compute.

## 5 · Review

Deliver the full **register** of state transitions and reachable exceptions, **footprint** budgets and complexity comparison, **independence** audit of oracle and paired inputs, and a clean **reproduction** of both economic anchors plus the slowest 10,000-position cell for each viable candidate from a fresh bank. Report why each alternative won or lost. Apply [the frozen decision rule](DECISION.md) exactly once.
