import PlacementAddresses
import PlacementOutput

/-! Narrow local path used to compare executable placement stages on
a single flat market. Code 6099 denotes a state outside this projection.
It must never be counted as a corresponding Rust refusal. -/
namespace Program.PlacementFlat
open LeanSVM

@[noinline] def zeroLeg (p : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU64 p 4) == 0 && (← loadU64 p 12) == 0 &&
    (← loadU64 p 20) == 0 && (← loadU64 p 28) == 0 && (← loadU64 p 36) == 0 &&
    (← loadU64 p 44) == 0 && (← loadU64 p 52) == 0 && (← loadU64 p 60) == 0 &&
    (← loadU64 p 68) == 0) 6099

@[noinline] def cross (ma ix : Ptr) : SolanaM Unit := do
  let count ← loadU32 ma 150
  if count == 0 then PlacementPosting.first ma (← loadU32 ix 63)
  else
    SolanaM.require (count == 1 && (← loadU32 ma 154) == (← loadU32 ix 63)) 6099
    zeroLeg (ma+154)

@[inline] def post (ma r ip dst ix endArgs actor margin snapshot prior : Ptr)
    (packed complete : Bool) : SolanaM Unit := do
  let slot ← inputAddr (if packed then ip+53 else ma+154) 96
  if packed then
    zeroLeg slot
    SolanaM.require ((← loadU64 ip 149) == 0) 6099
  else cross ma ix
  let cash ← if packed then loadU64 ip 45 else loadU64 ma 83
  let aggregate ← if packed then loadU64 ip 137 else loadU64 ma 91
  let scratch ← stackAlloc 16
  let total ← PlacementCost.flat scratch ix snapshot cash prior
  let rev ← loadU64 endArgs 0
  let id ← if packed then loadU64 endArgs 8 else loadU64 dst 42
  let gen ← loadU64 ix 108
  let bump ← loadU8 dst 9
  let opening ← if packed then pure (rev == 0) else do
    let m ← loadU32 dst 197
    pure ((← loadU8 (dst+201+44*m.toUInt64) 56) == 0)
  SolanaM.require (rev != 0xffffffffffffffff) 6025
  SolanaM.require (prior <= aggregate) 6013
  let held := total-prior
  let risk := held-(← loadU64 ix 84)
  PlacementPosting.book ma r slot (aggregate-prior) held total packed opening complete
  PlacementOutput.write dst ix margin r actor id gen (rev+1) risk total bump packed

@[inline] def individual (ix len dst key margin signing listing actor ma r snap st clock n pid : Ptr) :
    SolanaM Unit := do
  let endArgs ← PlaceWire.decode ix len false
  let derived ← stackAlloc 40
  let bump ← PlacementAddresses.legacy derived pid margin (dst+42)
  let prior ← CrossRequest.check ix len dst margin key derived signing listing actor ma r snap st
    (← loadU64 clock 0) (← loadU64 clock 32) bump
  post ma r 0 dst ix endArgs actor margin snap prior false (PlacementExtras.complete n 0)

@[inline] def page (ix len dst key margin signing listing actor ma r snap st layout clock
    first n pid : Ptr) : SolanaM Unit := do
  let endArgs ← PlaceWire.decode ix len true
  let derived ← stackAlloc 40
  let used ← if (← loadU64 endArgs 0) == 0 then do
    let _ ← PlacementAddresses.legacy derived pid margin (endArgs+8)
    PackedWitness.creation ma (← loadU64 endArgs 8) first n derived pid 0
  else pure 0
  let i ← PlacementExtras.index first n (r+10) pid
  let position ← Input.skipAccounts first i
  let ip := AccountView.dataPtr position
  let address := AccountView.keyPtr position
  PlacementAddresses.isolated pid margin ip address
  let bump ← PlacementAddresses.page derived pid margin address (dst+106)
  let prior ← PageOrderRequest.check ix len dst margin address ip key derived signing listing actor
    ma r snap st (← loadU64 clock 0) (← loadU64 clock 32) bump
  PlacementAddresses.isolatedRecord layout r
  post ma r ip dst ix endArgs actor margin snap prior true
    (PlacementExtras.complete n (used ||| (1 <<< i)))

end Program.PlacementFlat
