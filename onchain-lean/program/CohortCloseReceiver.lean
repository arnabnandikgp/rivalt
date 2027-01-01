import CohortCloseAccounts
import PlacementDraft
import PlacementExtras

namespace Program.CohortCloseReceiver
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open PlacementPortfolio (size)
open ReceiptFinalWords (Pair)
open ReceiptFinalWords.Pair (load small units)

@[noinline] def before (ctx r p layout : Ptr) : SolanaM Unit := do
  let old := ctx+240
  Tick.memberImage old p (p+81) (← loadU64 p 45) (← loadU64 layout 46)
  let indexed ← loadU8 old 0
  SolanaM.require (indexed == (← loadU8 r 81)) 6023
  if indexed == 2 then
    SolanaM.require (← Wide.zero (r+92)) 6023
  if indexed != 1 then return ()
  SolanaM.require ((← loadU8 r 82) == (← loadU8 old 1) &&
    (← loadU64 r 83) == (← loadU64 old 2) && (← loadU8 r 91) == (← loadU8 old 10) &&
    (← loadU64 r 92) == 1 && (← loadU64 r 100) > 0) 6023
  storeU64 old 19 (← loadU64 r 100)
  let a ← Tick.page ctx r old
  storeU64 ctx 416 a

@[noinline] def ready (ip c old next : Ptr) : SolanaM Unit := do
  let maximum ← loadU64 c 78
  let reserved ← loadU64 c 86
  SolanaM.require (maximum > 0 && maximum <= 100000000 && reserved <= maximum &&
    size next <= maximum-reserved) 6011
  CancelKeeperRow.position (ip+53) (size old) (old >= 0x8000000000000000)
  let n ← loadU64 ip 45
  let rem ← loadU64 ip 149
  SolanaM.require (rem < 1000000000000 && (n < Cash.cap || (n == Cash.cap && rem == 0))) 6011

/-- Compute initial margin on aggregate post-fill exposure. The old
marked claim is preserved, so only its negative part reduces eligibility. -/
@[noinline] def funded (ip c risk next : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 32
  let old ← loadU64 ip 57
  let price ← loadU64 risk 135
  PlacementTotals.weighted buf (size next) price (← loadU16 risk 177).toUInt64
  let margin ← Collect.ceiling buf 10000000000
  let cash ← loadU64 ip 45
  let reserved ← loadU64 ip 137
  let stress ← loadU64 c 94
  SolanaM.require (reserved <= cash && stress <= cash-reserved && margin <= cash-reserved-stress) 6011
  PlacementTotals.claim buf (ip+53) risk (size old) price (old >= 0x8000000000000000)
  let claim ← load buf 0
  let remaining := (units (cash-reserved-stress-margin)).add (small (← loadU64 ip 149))
  if claim.negative then SolanaM.require (!(remaining.lt claim.neg)) 6011

@[noinline] def take (ip r risk c draft : Ptr) : SolanaM Unit := do
  let prior ← loadU64 ip 57
  let delta ← loadU64 r 226
  let next := prior+delta
  ready ip c prior next
  PlacementDraft.build draft (ip+53) risk prior (size delta) (← loadU64 risk 135)
    (delta < 0x8000000000000000)
  CancelKeeperRow.position (draft+4) (size next) (next >= 0x8000000000000000)
  funded ip c risk next

@[noinline] def edit (ctx ip ex ly draft : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 ex 74) == 0 && (← loadU32 ex 75) == (← loadU32 ly 42) &&
    (← loadU16 ex 79) < (← loadU16 ly 54)) 6023
  before ctx ex ip ly
  memcpy (ip+57) (draft+8) 72
  memcpy (ctx+160) (draft+32) 48
  Tick.after ctx ex ip ly (← loadU64 ip 45)
  SolanaM.require (PlacementExtras.complete (← loadU64 ctx 24) (← loadU64 ctx 32)) 6028

@[noinline] def depart (ctx : Ptr) : SolanaM Unit := do
  if (← loadU8 ctx 240) == 1 then
    let a ← inputAddr (← loadU64 ctx 416) 4393
    Tick.depart a (ctx+240)

/-- Return the arrival generation and write it to the actual execution record.
The temporary contribution remains immutable across the page update. -/
@[noinline] def install (a member cap : Ptr) (stay : Bool) : SolanaM Ptr := do
  let cell ← Tick.cellAt a member
  let count ← loadU32 cell 0
  SolanaM.require (count < 0xffffffff) 6011
  if count == 0 && !stay then Owner.bump cell 4
  let current ← loadU64 cell 4
  let off := (← loadU8 member 10).toUInt64
  SolanaM.require (off < 64) 6021
  let atWhole := a+3881+8*off
  let whole := (← loadU64 atWhole 0) + (← loadU64 member 75)
  storeU32 cell 0 (count+1)
  storeU64 atWhole 0 whole
  storeU64 a 33 ((← loadU64 a 33) ||| (1 <<< off))
  Wide.add (cell+12) (cell+12) (member+27)
  Wide.add (cell+28) (cell+28) (member+43)
  Wide.add (cell+44) (cell+44) (member+59)
  Tick.consistent cell member
  Tick.backed cell whole
  SolanaM.require ((← Tick.envelope cell) <= cap) 6024
  return current

@[noinline] def arrive (ctx ly ex : Ptr) : SolanaM Unit := do
  if (← loadU8 ctx 328) == 1 then
    let stay := (← loadU8 ctx 240) == 1 && (← loadU64 ctx 416) == (← loadU64 ctx 424) &&
      (← loadU8 ctx 250) == (← loadU8 ctx 338)
    let b ← inputAddr (← loadU64 ctx 424) 4393
    let gen ← install b (ctx+328) (← loadU64 ly 56) stay
    storeU64 ex 100 gen

@[noinline] def migrate (ctx ly ex : Ptr) : SolanaM Unit := do
  depart ctx
  memcpy (ex+81) (ctx+328) 27
  arrive ctx ly ex

@[noinline] def finish (ma ip ex prior : Ptr) : SolanaM Unit := do
  let next ← loadU64 ip 57
  if prior != 0 && (next == 0 || PlacementDraft.short prior != PlacementDraft.short next) then
    Owner.bump ip 129
  Owner.bump ma 101
  Owner.bump ex 108
  Owner.bump ex 116

end Program.CohortCloseReceiver
