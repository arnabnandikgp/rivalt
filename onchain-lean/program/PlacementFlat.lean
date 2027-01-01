import PlacementGate
import PlacementDeparture
import PlacementAddresses
import PlacementOutput
import PlacementMarkets

/-! Narrow local path used to compare executable placement stages on
the flat quote, full preview, tick departure or a cross portfolio.
Code 6099 denotes a state outside this projection.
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

@[noinline] def activeCross (ma ix : Ptr) : SolanaM Unit := do
  let count ← loadU32 ma 150
  if count == 0 then PlacementPosting.first ma (← loadU32 ix 63)
  else
    SolanaM.require (count == 1 && (← loadU32 ma 154) == (← loadU32 ix 63)) 6099

@[noinline] def wire (slot ix snapshot cash prior : Ptr) : SolanaM Ptr := do
  let z ← loadU64 slot 4
  let scratch ← stackAlloc 96
  Collect.position slot (PlacementPortfolio.size z) (PlacementDraft.short z)
  PlacementGate.single scratch slot snapshot cash 0 prior (← loadU64 ix 84)
    (← loadU64 ix 68) (← loadU64 ix 11) (← loadU64 ix 108) ((← loadU8 ix 67) == 1)
    ((← loadU8 snapshot 213) != 0) ((← loadU8 ix 10) == 1)

@[inline] def post (active indexed : Bool) (ctx : Ptr) (ma r ip dst ix endArgs actor margin snapshot prior : Ptr)
    (packed complete : Bool) : SolanaM Unit := do
  let slot ← inputAddr (if packed then ip+53 else ma+154) 96
  if packed then
    if indexed then pure ()
    else if active then SolanaM.require ((← loadU64 slot 4) == 0 || (← loadU8 r 81) == 2) 6099
    else zeroLeg slot
    SolanaM.require ((← loadU64 ip 149) == 0) 6099
  else if active then activeCross ma ix else cross ma ix
  let cash ← if packed then loadU64 ip 45 else loadU64 ma 83
  let aggregate ← if packed then loadU64 ip 137 else loadU64 ma 91
  let total ← if active then wire slot ix snapshot cash prior else do
    let scratch ← stackAlloc 16
    PlacementCost.flat scratch ix snapshot cash prior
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
  if indexed then
    PlacementSlot.change slot (aggregate-prior) held total true opening
    PlacementDeparture.finish ctx ma r slot
  else PlacementPosting.book ma r slot (aggregate-prior) held total packed opening complete
  PlacementOutput.write dst ix margin r actor id gen (rev+1) risk total bump packed

@[inline] def individual (active : Bool) (ix len dst key margin signing listing actor ma r snap st clock n pid : Ptr) :
    SolanaM Unit := do
  let endArgs ← PlaceWire.decode ix len false
  let derived ← stackAlloc 40
  let bump ← PlacementAddresses.legacy derived pid margin (dst+42)
  let prior ← CrossRequest.check ix len dst margin key derived signing listing actor ma r snap st
    (← loadU64 clock 0) (← loadU64 clock 32) bump
  post active false 0 ma r 0 dst ix endArgs actor margin snap prior false (PlacementExtras.complete n 0)

@[inline] def page (active indexed : Bool) (ix len dst key margin signing listing actor ma r snap st layout clock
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
  let ctx ← if indexed then do
    let p ← stackAlloc 424
    PlacementDeparture.setup p pid first n (used ||| (1 <<< i))
    pure p
  else pure 0
  let height ← loadU64 clock 0
  let now ← loadU64 clock 32
  let prior ← if indexed then
    PageOrderRequest.checkWith ix len dst margin address ip key derived signing listing actor
      ma r snap height now bump (do
        TradeSnapshot.verify st snap height now
        let gen ← PlacePosition.isolated margin address ip r listing
        PlacementDeparture.prepare ctx r ip layout
        pure gen)
  else
    PageOrderRequest.check ix len dst margin address ip key derived signing listing actor
      ma r snap st height now bump
  if !indexed then PlacementAddresses.isolatedRecord layout r
  post active indexed ctx ma r ip dst ix endArgs actor margin snap prior true
    (PlacementExtras.complete n (used ||| (1 <<< i)))

@[inline] def portfolio (domain first ix len dst key margin signing listing actor ma r snap st clock n pid : Ptr) :
    SolanaM Unit := do
  let endArgs ← PlaceWire.decode ix len false
  let derived ← stackAlloc 40
  let bump ← PlacementAddresses.legacy derived pid margin (dst+42)
  let ctx ← stackAlloc 256
  PlacementMarkets.setup ctx domain pid first n clock
  let height ← loadU64 clock 0
  let now ← loadU64 clock 32
  let prior ← CrossRequest.checkWith ix len dst margin key derived signing listing actor ma r snap height now bump (do
    TradeSnapshot.verify st snap height now
    PlacementMarkets.prepare ctx ma margin r listing)
  let used ← loadU64 ctx 32
  let slot ← inputAddr (PlacementInsert.ptr ma (← loadU64 ctx 80)) 96
  let cash ← loadU64 ma 83
  let aggregate ← loadU64 ma 91
  let total ← PlacementMarkets.price ctx slot ix snap cash prior
  let rev ← loadU64 endArgs 0
  let id ← loadU64 dst 42
  let gen ← loadU64 ix 108
  let bump ← loadU8 dst 9
  let m ← loadU32 dst 197
  let opening := (← loadU8 (dst+201+44*m.toUInt64) 56) == 0
  SolanaM.require (rev != 0xffffffffffffffff) 6025
  SolanaM.require (prior <= aggregate) 6013
  let held := total-prior
  let risk := held-(← loadU64 ix 84)
  PlacementPosting.book ma r slot (aggregate-prior) held total false opening (PlacementExtras.complete n used)
  PlacementOutput.write dst ix margin r actor id gen (rev+1) risk total bump false

end Program.PlacementFlat
