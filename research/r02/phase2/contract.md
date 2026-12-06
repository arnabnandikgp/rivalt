# R02.2 binding publication contract

A maker can authorize the research gateway to quote from data it owns. The maker and governance sign enrollment for a specific synthetic lane. Thereafter the gateway can compute an exact gross for each requested size by reading two accounts. It does not call the maker executable, use a cached response from an earlier CPI, or assume the maker will answer later. This authority applies only to the isolated quote experiment. Making it authorize a real fill would require the existing financial plan, signed limits, nonce, tick movements and atomic commit.

## Two representations

Each side publishes at most 64 increasing, exclusive lot endpoints. A ladder region encodes `(end, offset)` as two little-endian u32 words. A spline region adds a third u32, `slope`. A spline here is piecewise affine in **marginal price per discrete lot**. Bid and ask sides can have different endpoints and parameters. Offsets are nonnegative and move outward within and between regions. For the zero-based lot index `j` in region `[s,e)`, the ask is `anchor + offset + slope × (j−s)`. The bid subtracts the same side-specific expression from the anchor. Ladder slopes are zero.

For an available size `q` and already consumed depth `d`, gross is the sum of the marginal prices at `d … d+q−1`. Each overlapping region contributes `k × (first + last) / 2`, exactly in whole quote atoms. The gateway walks the sorted query vector once. Every entry starts from the original consumed depth and inventory. Looking up alternatives does not cumulatively fill them. The independent TypeScript oracle subtracts two BigInt prefix integrals and also enumerates individual lots for small queries. [SBF evaluator](../probe/src/surface.rs) · [Independent oracle](reference.ts)

The publisher validates depth at up to 100 million lots per side and prices from 1 to 1 billion whole atoms per lot. It precomputes a permitted anchor interval from **both** sides. A delegated reprice checks that interval in constant work with respect to the number of regions. For validated data the largest gross is `10¹⁷` atoms and the trapezoid numerator is at most `2 × 10¹⁷`, both within u64. Tests also cover an exact aggregate above JavaScript’s safe integer range. The public control represents whole-atom marginals. It does not represent every fine-price shape supported by Rivalt.

Quoted capacity is limited by remaining depth and the published inventory caps. When the trader buys, available inventory room is `short_cap + inventory`; when the trader sells, it is `long_cap − inventory`, each floored at zero. The matched ramp uses ±100-lot caps and inventory +2. An unaffordable maker can still publish a price. Risk and collateral eligibility belong to the financial planner and were not exercised by this experiment.

## Accounts and update authority

| Account or message | Encoding and role |
|---|---|
| Synthetic lane | 144 bytes. Gateway-owned, with owner, market, inventory, bid/ask consumption, control/depth generations and the immutable bound publication key. |
| Publication header | 184 bytes. Tag at 0, lane at 8, owner at 40, updater at 72. Eight-byte words at 104–168 store anchor, sequence, slot, TTL, structural epoch, minimum and maximum anchor, long and short caps. Bytes 176–178 contain kind and side counts. |
| Publication body | Bids followed by asks. Allocated capacity is fixed at enrollment. Rewriting fewer entries clears the unused bytes. A larger shape must fit that account. Ramp footprint is 1,208 bytes for the 64-level ladder or 208 bytes for the one-region spline. Four levels per side occupy 248 or 280 bytes respectively. |
| Enrollment | Governance, lane owner and new publication sign. Gateway validates the lane owner, unbound registration slot, zero-initialized publication, both account owners and shape. It writes both sides of the lane/publication association atomically. |
| Anchor update | Opcode plus expected sequence and new anchor, 17 instruction-data bytes. Owner or delegated updater can write the publication. Slot and sequence advance. TTL, structural terms, lane and depth stay fixed. |
| Structural update | Opcode, expected sequence, anchor, TTL, caps, kind, two counts and active body. The owner signs. The gateway validates both sides, increments sequence and structural epoch, and preserves consumed depth. A quote pinned to the old structure rejects. |
| Read-only query | Same synthetic signed economic fields and size vector as C/D. Binding supplies the signing trader, read-only lane and read-only publication to the gateway. Including fee payer and gateway gives five static keys. A live quote needs eight. The payer is the only writable account in either quote transaction. |
| Returned bytes | The gateway returns the observed slot and one 24-byte exact-size/gross/status record per size, `8 + 24N` bytes. B has no inner response. Live scalar consumes N inner responses of 84 bytes; batch consumes one of `60 + 24N`. The actual transaction signs account addresses in all cases. |

A query checks the reciprocal lane/publication keys, gateway ownership, read-only privileges, signing trader, epochs, quote expiry, publication TTL and bounded sizes. The default approval epoch of one is fixed for this local binding registration. Revocation, reallocation, consumed-depth mutation by real fills and production migration remain open integration work. Distinct mirrored lanes allow matched comparison without granting two live authorizations over the same capital. The four-way diagnostic observes each representation in the same bank, compares hashes of the complete outputs (including slot), and checks the returned points against the independent oracle.

## What survives a producer failure

A still-valid binding publication remains readable when the owner stops answering or when the comparator’s CPI returns an error. Closing over public data also means the price can stay live until the TTL expires. A maker that needs immediate age-, trader- or inventory-dependent repricing must either publish frequently enough or use a suitable live strategy. Anchor changes can alter the price between signing and landing. In signed tests the original query observed the new anchor, while the query pinned to a superseded structural epoch rejected.

The measured outer read and update sets constrain which accounts could conflict. A publication update still conflicts with a quote reading that publication. The experiments ran sequential transactions on each bank. They provide no evidence about scheduling throughput, capital sharing or how many concurrent real fills can settle. No new runtime feature is enabled, no address lookup table is used, and all transactions use v1.
