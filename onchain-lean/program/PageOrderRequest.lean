import PackedWitness

/-! Packed placement reads the identifier directly after the revision.
The first stage records the legacy witness in the incoming account mask.
The second stage uses the selected page and isolated position. -/
namespace Program.PageOrderRequest
open LeanSVM

@[noinline] def witness (ix len ma first n key pid used : Ptr) : SolanaM Ptr := do
  let endArgs ← PlaceWire.decode ix len true
  let rev ← loadU64 endArgs 0
  if rev == 0 then
    PackedWitness.creation ma (← loadU64 endArgs 8) first n key pid used
  else return used

@[inline] def header (page margin position account derived : Ptr) (bump : UInt8) :
    SolanaM Unit := do
  SolanaM.require ((← loadU64 page 0) == 0xcb1bdbbd451a106e) 6004
  SolanaM.require ((← loadU8 page 8) == 1 && (← loadU8 page 9) == bump &&
    (← loadU8 page 106) < 2) 6025
  requireKeyEq account derived 6025
  requireKeyEq (page+10) margin 6025
  requireKeyEq (page+42) position 6025

@[noinline] def prior (page tail record market id rev : Ptr) : SolanaM Unit := do
  if rev == 0 then pure ()
  else
    let row := page+109+(id%16)*390
    Individual.prior row tail record market rev

@[noinline] def available (tail ip gen rev : Ptr) : SolanaM Ptr := do
  let reserved ← loadU64 ip 137
  if rev == 0 then
    SolanaM.require ((← loadU32 ip 145) < 32) 6011
    return reserved
  else PlaceReplace.available tail rev gen reserved

@[inline] def checkWith (ix len page maKey posKey ip account derived signing listing actor ma rec
    risk slot now : Ptr) (bump : UInt8) (read : SolanaM Ptr) : SolanaM Ptr := do
  let endArgs ← PlaceWire.decode ix len true
  let rev ← loadU64 endArgs 0
  let id ← loadU64 endArgs 8
  header page maKey posKey account derived bump
  let tail ← PackedPick.pick page (id%16) id (rev == 0)
  prior page tail rec listing id rev
  PlacePosition.check ix signing listing actor ma rec risk slot now true read
  available tail ip (← loadU64 ix 108) rev

@[inline] def check (ix len page maKey posKey ip account derived signing listing actor ma rec
    risk st slot now : Ptr) (bump : UInt8) : SolanaM Ptr :=
  checkWith ix len page maKey posKey ip account derived signing listing actor ma rec risk
    slot now bump (do
      TradeSnapshot.verify st risk slot now
      PlacePosition.isolated maKey posKey ip rec listing)

end Program.PageOrderRequest
