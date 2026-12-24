# Economic questions left open

The [approved research decisions](../../docs/DECISIONS.md) cover earlier funded credits, deterministic fully funded group recovery and a particular oldest-exposure experiment. GPR13 introduces no release decision. The following comparisons explain which decisions would be necessary before integration.

## Who can lose a hedge?

A two-lot distressed long faces a one-lot trader short and a one-lot maker short. With no receiver, the trader-only rule leaves one unmatched lot. Including the maker removes its hedge. In the [host example](EXPOSURE.md) one funded receiver takes the third lot first. The authority to force a market maker out remains unresolved. A tie between two otherwise eligible short vintages also determines whose hedge survives. The experiment assigns unique ranks and excludes makers from compulsory supply.

## Who receives the last unit?

Two gains of one internal unit belonging to the same owner participate in a market with total face three and budget two. The owner is owed one internal unit. Separate source floors would both be zero. If only the first source is clear, paying the unit there would let that source use a carry created jointly. Reserving it until both clear preserves a claim but delays access. Even then a destination must be selected if the sources are isolated. The journal records a joint receipt with no funds transfer. Its first storage row is an accounting convention.

The [unequal-face control](evidence/capital.json) gives one owner gains of 1 and 4 and separate debts of 3 and 5 funded with 1 and 4. Another owner has gain 3. Budget 5 on face 8 gives the first owner 3, the second 1 and dust 1. The two positive source floors total only 2. All 120 arrival orders and their duplicate deliveries yield the same owner amounts. Seven previously reserved units remain protected. The host model tracks lock values 3, 3, 2 and 0 as eligible face grows. It makes no transfer between isolated sources.

## When is a receipt liquid?

A one-unit award difference can matter even if it is much smaller than a withdrawable atom. The [lock example](FINANCIAL-SPEC.md) shows a discrepancy for partial closure. Issuance, eligibility for margin, payment destination and withdrawal are four separate decisions. Retaining old locks across a partial exit or combining floors across owners' sources requires an explicit assessment against existing rights. A future production design must also let the holder exercise a qualified earlier award during a later hold. This experiment only preserves backing.

## Which intervention can end a hold?

At a 30-atom loss and 12 collectible atoms, a funded receiver for all three lots eliminates compulsory reductions while leaving an 18-atom deficit. Eighteen drawable insurance atoms eliminate that deficit with exposure still outstanding. Neither event by itself authorizes a haircut, forced trade, reopening or change to who can withdraw. A timeout supplies no financial resources. Preserve affected-market holds, ordinary recovery and unrelated funded access.
