# Host models and their limits

[Decision](README.md) · [Signed evidence](EVIDENCE.md) · [Contract](CONTRACT.md)

## Can mixed states be valued exactly?

[Book generator](books.py) · [24 books](evidence/books.json)

Each of four sizes (500, 1,500, 5,000 and 10,000) has six exception populations (zero, one, 1%, 5%, 25% and all). The host baseline uses balanced pairs at 88. A single exceptional row changes cash. Additional pairs vary size, entry, funding checkpoint, realized trading, realized funding, isolated cash, old awards and owner identity. Flat claims, zero cash and fractional units occur. A maker label denotes an isolated account in this model. It does not simulate quoting, lane stress, reservation or takeover rules. Every synthetic age is unique. These distributions are reproducible stress inputs, with no estimated real-market frequency.

For signed quantity q, mark P, index F, signed basis net of current realized trading A, checkpoint contribution plus realized funding J and funded cash c, define t = qP − A and d = qF − J. Old rights have their own reserve. Funding is served first by a = min(c, max(d, 0)). The remaining claim is y = t − d + a. Surviving positive face is max(y, 0). Deficit is max(0, d − t − c). Collection is a + min(c − a, max(0, −y)). The zero-starting-pool balanced books satisfy gross = collected + deficit.

The P01 Leg reference realizes funding. A separate three-band function evaluates each row. Canonical payoffs use multipliers. Other positions enter GPR11's [range index](../gpr11/index.py) in blocks of at most 128. Across six price/index points per book there were 612,000 individual comparisons and 144 matching aggregate valuations. At 10,000 fully exceptional rows the index stored 127,500 price entries and the largest query used 1,816 prefix evaluations. Metadata, searches and account loads are additional costs. This is host arithmetic with arbitrary-precision integers.

The ledger exercise checks nonnegative cash, zero net lots, separate prior reserves, collection, assignment and dust. Cumulative owner floors in reverse delivery order with duplicate delivery matched eager owner floors. Summed over independent valuations, the difference from isolated per-source floors was 4,778 internal units. This is a test of the payout function. A complete executable plan must establish who can be closed and what remains locked.

**Collision inside one tick.** Take two one-lot longs, each with cash 11 at mark 95. Entries 94 and 108 give risk coefficients 83 and 97. Entries 101 and 101 give 90 and 90. All four coefficients lie in the same [82,102.5) tick. Both books have the same quantity, cash, signed basis and coefficient totals. The first pair has gross 1 and deficit 2. The second has neither. Identical opposite legs can balance both examples. One count plus tick totals cannot determine the positive parts.

## Can the same proof cover unequal payoffs?

[Envelope model](envelopes.py) · [Results](evidence/envelopes.json)

Yes for some live valuations. Group rows of equal signed q. Keep counts, sums and extrema of A, J, J+c, A−J and A−J−c. When q(P−F) is below every A−J−c, all current gains vanish and every scope contributes its entire c. When every row is solvent, test whether one funding band and one sign for the remaining claim apply throughout. In that case the payoff is affine on the group. Otherwise defer the group. Equality can settle arithmetic without proving liquidation eligibility.

In 23,814 small pair tests, 15,734 certified results agreed exactly with explicit sums and 8,080 deferred. For a fully exceptional 10,000-row book at mark 55 and index zero, partition by account type and q, then optionally bin A−J−c and J by fixed widths.

| Bin width in atoms | Buckets | Rows in certified multi-row groups | Singletons | Rows needing further work |
|---|---:|---:|---:|---:|
| Unbinned | 21 | 87 | 0 | 9,913 |
| 16 | 923 | 6,786 | 176 | 3,038 |
| 4 | 4,567 | 5,431 | 2,641 | 1,928 |

Finer buckets can make the deferred count look much better by turning many groups into individual records. Measure both. At price 101 and index −2, the 16-atom partition certified only 3,389 grouped rows. The experiment rebuilds extrema from originals. Deletion of an extremal member, bounded updates, and authenticating a complete partition are unsolved on the bank.

The added cash in the signed long trial is a useful example. All effective one-lot cash balances are at most 26, and even the highest allowed integer mark of 57 produces a 31-atom debit. A trustworthy bound and aggregate cash could eliminate this exception for valuation. The six-account-source cap is a property of this prototype. It says little about the intrinsic complexity of variable cash.

## Can the exposure operation finish?

[Matching control](matching.py) · [Results](evidence/matching.json)

The matching pass starts from the same original positions. It excludes distressed sources from the opposite queue, requires nonnegative open gain and strictly positive maintenance surplus under a 5% assumption, and conservatively excludes earlier award support. A two-sided walk and independently computed priority prefixes must select exactly the same quantities. The P01 fill comparison preserves every claim and zero net lots at the common price. The control uses unique synthetic opening ordinals, without a tie policy or a claim that position age reconstructs mixed-age lots.

| Eligibility sensitivity | No gap | Gap without open debtor | Insufficient opposing lots | Quantity matched | Matched with a survivor needing additional support under cash-only check |
|---|---:|---:|---:|---:|---:|
| Qualifying traders and makers | 28 | 2 | 11 | 103 | 70 |
| Qualifying traders only | 28 | 2 | 40 | 74 | 52 |

The last column is a subset of matched cases. It excludes every profit award as support, so it cannot establish insolvency. Each survivor needs its actual live health including the permitted award support. Across the first sensitivity 65 counterparties were partially reduced. This is one greedy rule without incremental receiving capital. Failing it does not prove that no exposure plan exists. Neither choice of eligible makers has been approved for release.

## Review under activity

[Workload](activity.py) · [576 traces](evidence/activity.json) · [Release arithmetic control](orders.rs)

The queue contains the exception population only. Each landed turn checks up to ten positions. A mutation resets the whole scan, one of four roughly equal pages, one position, or updates a contribution at write time. The last approach still needs an initial scan and pays a separate logical update per mutation. Work coalesces. A speculative batch is discarded on restart. Runs end after twelve quiet scan lengths of edits and then drain without edits. A successful final batch can seal atomically in this model.

| 500 exceptions among 10,000 | Quiet | Distributed every third turn | Nine targeted edits per turn | Ten per turn | Nine plus every eighth service turn missed |
|---|---:|---:|---:|---:|---:|
| Whole scan | 50 | held | held | held | held |
| Page | 50 | held | held | held | held |
| Individual | 50 | 51 | 491 | held | held |
| Writer update | 50 | 50 | 50 | 50 | 57 |

Values are turns, with held denoting no completion during the 600-turn edit window. Nine targeted edits produce 4,410 rechecks before the individual review completes. Writer maintenance instead does 450 updates by turn 50, with no CU or contention claim. A separate trace dirties one item before each of 100 consecutive seal attempts. An empty queue earlier in the slot is insufficient. Liveness needs either an atomic final step with a genuine service margin or sufficient fully maintained information to cut immediately.

Twelve [release-core](../../crates/financial-core/src/intents.rs) transitions check placement, reduce-only replacement, partial execution, cancellation and expiry. The sibling reservation stays at seven atoms. The harness supplies a local sequence counter. Thirty rows yield sixty stale receipt rejections after values return to their earlier levels. The counter is modeled. The bank still blocks both resting placement entrypoints for these research markets. No signed reservation-changing GPR12 seal is claimed.

The release portfolio arithmetic independently checks a complete two-market wallet. With cash 10 and two eight-atom losses, isolated checks incorrectly suggest two atoms left on each leg. The complete wallet has equity −6. With an eight-atom peer gain, an eight-atom target loss, one reserved atom and one funded internal unit above ten atoms, equity is ten atoms plus one unit but funded eligibility is one atom plus one unit. A peer reprice changes the result without any target-market fill. A general implementation needs every affected wallet dependency.

## Bounded proofs

[Four Kani harnesses](proofs.rs) with five reachable cover goals check exact partition arithmetic under the disjointness premise, checked addition over all u32 inputs, increment bounds for up to 100,000 members with at most 18 extra atoms, and equality of two owner floors for 8-bit pools and denominators. The algebraic argument in [the contract](CONTRACT.md) extends the last identity to larger positive denominators. The proofs cover neither account authentication nor all financial writers, transaction scheduling, program-wide arithmetic nor a universal recovery guarantee.
