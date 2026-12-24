# What the reference checks can establish

## Independent reconstruction

[Reference](reference.py) rebuilds each synthetic book from size and variation count using [P01](../../tests/reference/ledger.py). It tracks average entry and realized categories instead of trusting page sums. Inputs pair opposite exposures and categories. The varied prefix uses 1, 2 and 4 lots, periodic flat rows, entries 96 to below 104, fractional cash, prior rights, signed trading and funding, maker and cross flags and adjacent shared shorts. An odd count changes the next long's cash by one atom. The rest of the population uses two long cash classes and a common short class. The variation count describes fixture inputs. Every row requires review in every native case.

The reference applies two deposits, a cash release to a free allocation and a matched voluntary close. It computes collections from individual positions, walks the counterparties in rank order, checks that fills at the mark preserve claims, reconstructs funded balances and owner awards, and verifies totals after each cut. It serializes its own economic rows, proposed fields and padding. [Audit](audit.py) compares three SHA-256 digests per case, financial totals at both seals, signed refusal codes, review traces, work counts and LiteSVM results. Address identity and scheduler ordering are separate native observations. Sharing a fixture specification is necessary for comparable inputs. These checks are independent of the Rust transition implementation.

## How narrow are the positive cases?

[The wider screen](stress.py) uses the shuffled, fractional [GPR12 books](../gpr12/books.py) across four sizes, six mixes and six price/index pairs. It compares every gain, debit and gap with the P01 calculation. It then counts initial reasons to stop, using a hypothetical seven-atom allowance, unique synthetic age order and cash-only post-event maintenance. The maker comparison admits maker distress and compulsory maker reductions together. Changing both premises is a sensitivity check. Nothing here approves either.

| First outcome | Trader-only | Including makers |
|---|---:|---:|
| No deficit | 28 | 28 |
| Maker deficit stops review | 94 | 0 |
| Fully covered by allowance | 2 | 2 |
| Too little opposing exposure | 4 | 11 |
| Survivor misses funded screen | 3 | 70 |
| Passes economic screen | 13 | 33 |

These [144 valuations](evidence/stress.json) per column give no frequency estimate. The same case can have multiple obstacles. A pass does not imply address coverage, an executable match, actual post-award portfolio health, a permissible policy or an on-chain transaction. Weak cash-only health also does not prove that a complete wallet is unsafe. The broader result explains the gap between matching quantities and permitting a market to reopen.

## Optional grouping and deferred calculation

[Deferred replay](deferred.py) evaluates the identical signed economic inputs with exact row evaluation, memoized identical coefficients, alternating pages invalidated and everything invalidated. All per-row terms must agree before applying a common calculation. It then walks rows using an eligible quantity cutoff, reserves the complete budget, visits owners in reverse, ignores duplicate deliveries, and checks remaining dust and both projected row digests. It uses the single distressed side of the positive matrix. Changing inputs between review and commitment remains outside this equivalence check.

| 10,000-row case | Off | Identical inputs grouped | Alternating pages excluded | Fully invalidated |
|---|---:|---:|---:|---:|
| Baseline G1 | 10,000 | 6 | 5,005 | 10,000 |
| Baseline G2 | 10,000 | 5 | 5,005 | 10,000 |
| Fully varied G1 | 10,000 | 10,000 | 10,000 | 10,000 |
| Fully varied G2 | 10,000 | 6,482 | 8,253 | 10,000 |

Counts are [term evaluations](evidence/deferred.json). Building the key map, expanding membership, checking health, attributing age and serving each owner still require individual data. There is no signed grouping comparison on this bank. Invalidation is modeled by routing affected rows directly to exact calculation. The candidate would need authenticated summaries maintained by the actual writers.

## Bounded verification

[Kani](proofs.rs) invokes the same [arithmetic](bank/src/math.rs) as the local bank. Four harnesses passed and all five coverage goals were reached.

| Property | Bounds |
|---|---|
| Funding-first conservation, limited collection, exhausted cash on a deficit | Signed 16-bit trading and due, unsigned 16-bit cash |
| Adjacent prefixes consume the same total as one combined interval | Unsigned 32-bit need and prefix, two unsigned 8-bit capacities |
| Two owner floors differ from the joint floor by at most one, within budget | Faces 0–7, gross 1–15, budget 0 to gross, combined face at most gross |
| Cleared face is bounded, full clearance releases all, partial clearance retains a positive remainder for positive face | Face 0–255 and 0 to 4 lots with remaining lots bounded by opening size |

These are arithmetic results. No proof covers the Solana state machine, arbitrary 128-bit registers, authorization, writer completeness, payment, termination or the global economic policy. [Progress](LIVENESS.md) and [capital](EXPOSURE.md) use separate deterministic host simulations.
