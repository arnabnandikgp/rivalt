# Mixed inventory and historical awards

The owner delegated the experimental choice. Use proportional release consistent with average-cost positions. A signed position is fungible within its own scope. Adding exposure buys no historical claim. When a fill closes a fraction of the current side it releases the same fraction of the remaining historical right. Never let an owner label the lots sold. Each generation's price, funding checkpoint, face and recovery ratio stay fixed.

| Action | Absolute lots on original side | Cumulative credit on a 10-atom award |
|---|---:|---:|
| Seal two old lots | 2 | 0 |
| Add two | 4 | 0 |
| Close one | 3 | 2.5 |
| Add one | 4 | 2.5 |
| Close one | 3 | 4.375 |
| Close three or reverse through zero | 0 | 10 |

At the first close, old-first gives 5 and new-first gives 0. The proportional choice gives 2.5. Partial units in this example are internal credits. SPL withdrawals require whole atoms. A gain earned after the cutoff follows ordinary accounting even when historical rights remain locked. Reversal releases the original claim once and the newly opened side starts without it. There is no force-close authority in the unlock rule.

## Arithmetic

Let H be one eligible open face, C the same scope's separately unlocked eligible face, and R/G the frozen reserve ratio. Start the locked fraction L at 1. Let q and q′ be the signed quantities immediately before and after a committed transition.

- Flat or reversal sets L′=0 and retires this right.
- A same-side reduction sets L′=L × |q′|/|q|.
- A same-side addition leaves L unchanged.
- The cumulative credit is floor((C+H(1−L′))R/G). Only the difference from the last posted credit can be allocated. Never floor each fragment independently. Never round the whole award before applying the release fraction.

For a fixed side with no intervening additions, the products telescope. Splitting a close cannot change the resulting credit. A new addition changes the economic pool of exposed lots and legitimately affects the next partial close. With several claims the owner rule must sum exact released contributions under the previously agreed capital locks before authorizing any joint units. This adapter covers one historical open award per owner, with an optional already-unlocked same-scope face in the host comparator. The full-book bank separately tests combining flat sources. Neither implementation solves the general multi-generation, multi-lock case.

### Exact fixed-width trial

[Right](extension/src/lib.rs) stores n/d, the locked fraction **per current lot**. L=|q|n/d. A partial reduction changes only q. On addition, cancel common factors before dividing L by the larger quantity. Preflight dG ≤ 2¹²⁷−1 on entry and every new addition, so every subsequent reduction down to flat is representable. The numerator used by [pro_rata](src/lib.rs) is (C+H)d−H|q|n. A full closure bypasses the product. The immutable Terms come from the in-program book and signed matched fills advance the position sequence.

If a single right already credits ceil((C+H)R/G)−1, a strictly positive remaining fraction cannot change any later pre-close floor. For zero recovery the maximum is zero. The terminal representation skips further denominator growth. This relies on fixed total face and one scope. It is unsafe to apply the shortcut when another contributor can subsequently change the owner floor.

[5,005 exact replay paths](evidence/mixed.json) compared with independent Python fractions. There were 60,794 accepted additions, 61,622 partial reductions and 5,005 flats or reversals. The exact implementation refused 2,613 attempted additions. No valid reduction or final close was refused. The harness distinguishes malformed repeats and already-retired transitions. Both signs, fractional and whole internal amounts, 512 alternating halvings, and a later reversal are covered. A [release core control](tests/compat.rs) also realizes subsequent trading and funding at changing indices.

The arithmetic is **unsuitable as an unrestricted production addition rule**. With 1,000 lots, a face of 1,000,000 units and reserve 999,999, repeatedly selling one lot and adding one back multiplies L by 999/1000. The tenth re-addition exceeds this representation. All possible remaining reductions are still executable in the arithmetic test. Real admission checks apply independently.

### Bounded interval comparator

The [host comparator](extension/src/bin/envelope.rs) keeps lower and upper bounds on remaining face with 28 extra decimal digits below the smallest accounting unit. It rounds outward at each close. A size limit of 10⁸ lots lets each fractional product fit u128. The two cumulative payout floors can certify a unique value only if they agree. Pure additions leave both endpoints unchanged. Zero remaining exposure gives exact full release. Per reduction the interval widens by less than two extra precision units, while earlier error is multiplied by at most one.

[5,009 paths](evidence/envelope.json) included 132,208 changes and 834 ambiguous observations. All exact amounts were inside their intervals. On the original sample, there were 5,244 changes from the first fixed-width refusal across 821 paths. All 5,244 had a unique interval result. A **constructed counterexample** rules out treating this happy result as a guarantee.

Let H=3⁴⁹ internal units, G=3⁵⁰−1, R=3, C=0 and q=3. Close two, then restore two repeatedly. The exact storage test refuses the 30th addition. Following the desired path regardless, at the 50th sale H(1−3⁻⁵⁰)R/G is exactly 1. The interval says either 0 or 1. Extra fixed precision alone cannot justify choosing either endpoint.

**Practical conclusion.** Keep the exact computation as a differential oracle. Prefer per-lot exact arithmetic while representable. A certified interval can accelerate a fallback, but ambiguity still needs an exact method. A future design could keep authenticated factors only for mixed periods and support exact reconstruction on demand. It must prove availability and worst-case resource cost. Never silently round away an owner's unit, defer a valid payment, block forced closure or make an unlimited-history promise. No new restrictions or payout fallback are enabled here.
