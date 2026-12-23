# Experimental accounting contract

[Source overlay](assemble.py) · [Takeover and conversion](recovery.rs) · [Arithmetic](statistics.rs) · [Signed fixture](../../tests/rpc-contract/gpr3.ts) · [Independent replay](replay.py)

## Isolation and state

Use a fresh disposable bank. The generator copies the pinned workspace sources to `target/gpr-bank`, checks the control diff and requires one match per edit. Only this generated image can run the recovery extension. Test markets 14 and 15 are opt-in by fixture. A canonical fee-lane witness on the insured individual takeover selects the test path. All ordinary release account seeds and instruction encodings serve as controls. The isolated test image makes the risk snapshot writable on individual takeover. Do not use its ID, bytes, schema prefix or signing convention for deployed state.

| Account in disposable bank | Added bytes | Authority and meaning |
|---|---:|---|
| FeeCounter | 40 | i64 signed review delta, i128 signed flat face delta, i128 running divisor certificate. The usual four PDAs per market. |
| Isolated | 1 | Boolean marking a positive flat historical source. Meaning is specific to this single seal. |
| SettlementShard | 105 | i64 review offset, i128 prior paid face, one ineligible flag and five i128 values for initial face, award, remaining reserve, unconverted face and uncovered loss. |
| CashLedger, fee lane, market risk, positions inside cross portfolios, tick and receipt data | 0 | Existing allocation and authentication rules. The physical ledger's settlement balance includes the reserved amount. |

The settlement extension has 8 + 16 + 1 + 5×16 bytes. The lab decoder removes the checked extra isolated byte for ordinary reads. The SDK retains its release wire checks. The test reads reserve fields directly from the end of the lab account. A production integration would need versioned identities, account lengths, effective read contracts, events and migration controls. A zero-initialized set of counters attached to a live market proves nothing.

## What clearing checks

For each isolated source define the skippable class by stored q, signed basis, checkpoint and funding all zero and trading ≥ 0. In the test slice this is an empty row or a flat trading credit. All other isolated rows require review. Every nonempty cross leg requires review, including flat credits. These predicates use stored coefficients. A price update by itself does not change the count.

For an ordinary fill, clearing changes the selected authenticated fee stripe once per affected financial source, including both executed makers if present. Unused nominees have no financial delta. The effective count and face before recovery are

```text
N = Σ stripes Δreview + collective offset
G = Σ stripes Δflat − full prior isolated payments
Δreview = reviewed(after) − reviewed(before)
Δflat   = skippable_face(after) − skippable_face(before)
```

A stripe can be negative when entry and exit route through different counterparties. Only the sum is a count. The existing fee sweep resets pending fees and fills, retaining the distinct accounting sums. For a qualifying earlier collective closure with a new receiver the offset changes by 1 minus the retired member count. Frozen members remain linked to the old receipt. They leave the live census at economic transfer, once. Subsequent materialization has no second census effect.

At the transfer clearing verifies all four stripes and the fee lane by address and market, with no unswept whole insurance entitlement. It accepts exactly N distinct live witnesses including the actual borrower, each with canonical execution/financial identity and current membership where applicable. Remaining account aliasing is refused by the release account loader. For every additional witness the lab requires nonzero q, B = qP, J = qF and zero realized trading and funding. A cross witness must have no active liquidation session. All sampled signed lots sum to zero. This restrictive condition eliminates all other open profits and debts, including any opposite with open profit available to absorb the ADL sacrifice. A failed test of that condition says only that the fast path cannot decide.

The borrower must be an isolated trader with a current verified negative equity, no live orders or reservations, no owner carry and an ordinary eligible funded receiver. The existing planner enforces exact maintenance, collateral, size, stress, sequence, policy and tick conditions. Require first default epoch, funding epoch zero, no unresolved cross hold, no prior GPR seal, no disqualified history, empty ordinary settlement and dust, and zero previous insurance refund. Previously reserved collective resources remain outside spendable settlement. Missing capacity, missing witnesses or an unsupported combination must leave positions intact.

## Financial proof for the admitted slice

Use the [venue equations](../../docs/design/01-architecture-and-math.md). All aligned monetary values below are integer accounting units. One atom spans 10¹² such units in the local unified bank.

- The distressed account closes q at the authenticated mark. A funded receiver takes exactly q there. The ordinary opposite stays with its owner. The signed sum is unchanged. Risk removal and insertion are in the same transaction.
- Let C be actual collected cash, D the remaining magnitude of the borrower's verified negative claim and G the independently counted eligible flat face. Require C + D = G. This uses the narrow zero-outside-net assumption. In general the identity is G = S + D − X − O, with O the signed value of excluded rights, S all settlement and X the named journal. A nonzero unknown O must never be silently ignored.
- Compute I from the smaller of backed insurance and the remaining gross epoch allowance. This experiment requires 0 < I < D. A real SPL transfer changes custody and settlement by I. Maximum cover is insufficient. Protocol fees, rights from other markets and prospective funding provide no spending authority.
- Atomically reserve R = C + I, extinguish D and reduce historical face by G − R = D − I. Clearing removes C from active allocations and adds R to settlement. Physical custody increases by I. The per-source and aggregate signed changes reconcile independently.

| Economic movement | ΔT signed claims | ΔS settlement | ΔX journal |
|---|---:|---:|---:|
| Matching exposure transfer at mark | 0 | 0 | 0 |
| Collection from borrower | +C | +C | 0 |
| Actual insurance draw | 0 | +I | +I |
| Cancellation of verified debt | +D | 0 | −D |
| Historical impairment | −(G−R) | 0 | +(G−R) |
| Payment of an award A | −A | −A | 0 |

Each row satisfies ΔT − ΔS + ΔX = 0. The atomic commit stores the reserve and extinguished amount alongside the existing insurance journal. The replay reconstructs these postings from their causes. The release event stream lacks the new reserve and conversion semantics, so a release indexer cannot reconstruct this book from ordinary events alone.

The award for face g is A = gR/G. Divide the ratio by gcd(G,R). Let d be its denominator in lowest terms. To pay only whole atoms require g divisible by d × 10¹². Clearing retains the gcd of all flat faces seen, including departed ones. If that certificate divides into valid whole awards, all remaining faces qualify. Stale factors can produce conservative refusal. This avoids discretionary dust distribution and applies no new rounding policy. No positive minimum divisible across all markets is assumed.

The sealed reserve is a subset of posted settlement, excluded from ordinary pool availability. A tagged row cannot trade through its old credit. On authorized full payment, release only its award and consume it in the same instruction. Overflow, a partial request, a minimum above the award, an unauthorized caller or a replay must never transfer extra funds. Incrementally decrease remaining face and reserve. They reach zero together. The original owner and margin scope remain unchanged.

## Writer coverage and gaps

All paths below are relative to [clearing](../../programs/clearing/src). A code-path audit is weaker evidence than a landed test.

| Writer | Test-bank treatment | Evidence or missing qualification |
|---|---|---|
| Creation, deposits, root transfers and external withdrawal in lib.rs | Financial roots begin empty. Cash affects current health but does not create historical profit. A nonempty account cannot be deleted or freely reallocated. | Signed deposits and withdrawal into a claimant's wallet. A deposit into the free root alone cannot cure an open isolated position. |
| execution/mod.rs and nominees.rs | Hook after final selection and before atomic movements. Same four fee writers. Both isolated and cross participants counted. | Signed explicit waves and shared cross entries. Separate BTC JIT unaffected. Menu, maker unwind and durable execution join the common engine by inspection. Their complete new combinations are unqualified. |
| execution/resting.rs and packed pages | Reservations remain subject to standard funding checks. No takeover of a source with active orders. | Release checks retained. The lab does not complete a recovery with live durable orders on all participants. |
| inputs.rs and funding checkpoints | Current mark, revision, epoch and claim categories rechecked. Funding due refuses execution. | Signed oracle movement and real hour-boundary refusal. Finalized funding during review was exercised on the host only. |
| execution/withdrawal.rs and settlement.rs | Generic Slot writes in the two markets must preserve classification and flat face. Explicit exceptions use separate hooks. A pre-seal isolated payment must consume the full tagged face. | Signed maker release, top-up, stale revision refusal and funded claimant exit. Class-changing collection and cross settlement are restricted in the lab. |
| capital.rs, fee_counter.rs and insurance.rs | Sweeps retain census fields. Existing paid insurance, gross draw and refund rules remain authoritative. A separate ordinary debt resolution invalidates the experimental shortcut. | Signed fee fold, partial draw and transaction rollback. Refund-bearing histories excluded. |
| execution/takeover.rs, adl.rs and collective.rs | Ordinary covered closures and ADL invalidate the shortcut. Collective closure updates the offset. Nonempty receiver, draw, deficit or held refund disqualifies that history. | Signed prior positive receipt, old-generation refusal and later settlement. Independent full-pair release tests remain the ADL control. |
| execution/cross_session.rs | Active cross holds block the seal. The experiment admits only unchanged zero-PnL cross witnesses without an active session. | Signed multi-market overlap. Host checks scarce cash, canonical allocation and rollback. Full cross recovery remains open. |
| Additional generations, vaults and indexer | No general on-chain conversion or release client for later epochs. No LP or external-authority special case. | Real second hold preserves the previous reserve. Multi-generation accounting is a host control. No signed vault or finalized SQL qualification. |

The lab intentionally refuses some release actions in the test markets. It must never replace release clearing. Even exact source counting does not establish keeper availability, authenticated enumeration, the legitimacy of the haircut policy or general integration safety.

## A moving book

[writers.py](writers.py) checks the incremental invariant against all positions after each accepted action in the independent ledger. It covers more writer combinations than the sealed SBF slice. A missing non-fill update has a small counterexample. A 10-atom debt and 10-atom credit have N = 1. Collection removes the debt and gives N = 0. Payment removes the remaining face. Both financial transitions satisfy the three laws even if a parallel recovery index missed either change.

[temporal.py](temporal.py) compares conditional strategies on two two-lot bankruptcies, four separate one-lot shorts, another reducible pair, two independent receiver balances and an unrelated account. Use current q, B, trading, funding plus J, cash and reservations. At the current P and F compute U = qP − B and V = trading + funding + J − qF. Collect min(free cash, max(0, −V − min(U, 0))) for the integral fixtures. This collects due funding before allowing a positive open gain to absorb unpaid debt within the same scope. A foreign isolated balance cannot be used. An eager leg-by-leg preparation and a coefficient-based projection must match before assigning any recovery amount.

| During review | What the experiment says |
|---|---|
| Freeze affected actions | Four mutations per trace would wait, including collateral and a reduction. Changes to market context still require current health evaluation. |
| Keep a historical copy only | Every deliberately changed trace had at least one stale projected collection or signed claim. A copy has no spending power over subsequently moved cash. |
| Restart on every relevant change | The pessimistic comparator discards one whole eight-source pass per revision. It requires no local dirtiness proof, but has no bounded completion under continuous writes. |
| Versioned inputs and local rechecks | Five changed accounts per trace sufficed in this workload. Always evaluate final health from current market inputs. For 1,500 simulated reviews with capacity 16 per round, eight revisits per round cost 2,988 reads. Sixteen per round left all 1,500 pending after 300 rounds. |

The latter is a scheduling model. A viable implementation still needs clearing-enforced dirty membership, a progress rule and atomic financial completion. New deficits, active reservations, withdrawals and owner rights cannot be frozen or cancelled for convenience. In particular temporary uncertainty about an award never supplies independent eligibility for liquidation.
