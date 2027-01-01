import PlacementClose
import PlacementPortfolio

/-! Construct the full proposed position in the six scratch cells.
The row starts at p+4 so its quantity and the four 128-bit fields
are aligned. The last cell is for the allocated cost of a close. -/
namespace Program.PlacementDraft
open LeanSVM

@[inline] def short (q : Ptr) := decide (q ≥ 0x8000000000000000)

@[inline] def post (q lots : Ptr) (buy : Bool) := if buy then q+lots else q-lots

@[inline] def checkpoint (dst snapshot q : Ptr) : SolanaM Unit := do
  Wide.times dst (snapshot+181) (PlacementPortfolio.size q)
  if short q then Wide.negate dst dst

@[noinline] def basis (dst realized slot lots limit : Ptr) (buy : Bool) : SolanaM Unit := do
  PlacementClose.ticks dst lots limit (!buy)
  Wide.add dst dst (slot+12)
  Wide.add dst dst realized

@[noinline] def close (p slot q lots limit : Ptr) (buy : Bool) : SolanaM Unit :=
  PlacementClose.realized (p+48) (p+80) (slot+12) (PlacementPortfolio.size q) lots limit
    (short q) buy

@[inline] def trading (p slot q lots limit : Ptr) (buy : Bool) : SolanaM Unit := do
  close p slot q lots limit buy
  basis (p+16) (p+48) slot lots limit buy
  Wide.add (p+48) (p+48) (slot+44)

@[noinline] def funding (p slot snapshot q next : Ptr) : SolanaM Unit := do
  checkpoint (p+32) snapshot q
  Wide.add (p+64) (slot+60) (slot+28)
  Wide.sub (p+64) (p+64) (p+32)
  checkpoint (p+32) snapshot next

@[inline] def build (p slot snapshot q lots limit : Ptr) (buy : Bool) : SolanaM Unit := do
  let next := post q lots buy
  trading p slot q lots limit buy
  funding p slot snapshot q next
  Wide.set p 0 next

@[noinline] def check (p slot snapshot lots limit : Ptr) (buy : Bool) : SolanaM Unit := do
  let q ← loadU64 slot 4
  let next := post q lots buy
  build p slot snapshot q lots limit buy
  Collect.position (p+4) (PlacementPortfolio.size next) (short next)

end Program.PlacementDraft
