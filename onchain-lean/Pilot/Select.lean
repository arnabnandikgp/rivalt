import LeanSVM.Input
import Pilot.Terms

/-! The FV07E two-lot input projection, followed by one extra u64 reservation.
The price and balance caps here are fixture bounds, not venue limits. -/
namespace Pilot.Select
open LeanSVM

@[inline] def loss (long : Bool) (basis marked : UInt64) : UInt64 :=
  if long then (if basis > marked then basis - marked else 0)
  else if marked > basis then marked - basis else 0

@[inline] def makerOk (buy : Bool) (price lots funds : UInt64) : Bool :=
  275 * lots + loss (!buy) (price * lots) (2500 * lots) <= funds

/-- Result words are x,y,z,gross,fee,net,cash,q,basis. Internal words 9 and 10
record whether the incumbent is funded and how many admissions were attempted. -/
@[noinline] def consider (row out : Ptr) (x y z : UInt64) : SolanaM Unit := do
  if x != 0 && (← loadU64 row 32) != 0 then return ()
  let buy := (← loadU64 row 8) == 1
  let a ← loadU64 row 40
  let b ← loadU64 row 48
  let c ← loadU64 row 56
  let gross := a * x + b * y + c * z
  let fee := routeFee gross
  let limit ← loadU64 row 72
  let maxFee ← loadU64 row 80
  if fee > maxFee then return ()
  let net := if buy then gross + fee else gross - fee
  if (if buy then net > limit else net < limit) then return ()
  -- Singles precede pairs in the tie order. Equal scores keep the earlier route.
  if (← loadU64 out 72) != 0 then
    let incumbent ← loadU64 out 40
    if (if buy then net >= incumbent else net <= incumbent) then return ()
  let checks ← loadU64 out 80
  SolanaM.require (checks < 4) 7001
  storeU64 out 80 (checks + 1)
  let cash ← loadU64 row 16
  let reserved ← loadU64 row 96
  if !(fits cash reserved fee (500 + loss buy gross 5000)) then return ()
  if !(makerOk buy a x (← loadU64 row 24)) then return ()
  if !(makerOk buy b y (← loadU64 row 64)) then return ()
  if !(makerOk buy c z 555) then return ()
  storeU64 out 0 x
  storeU64 out 8 y
  storeU64 out 16 z
  storeU64 out 24 gross
  storeU64 out 32 fee
  storeU64 out 40 net
  storeU64 out 48 (cash - fee)
  storeU64 out 56 (if buy then 2 else 0 - 2)
  storeU64 out 64 (if buy then gross else 0 - gross)
  storeU64 out 72 1

@[inline] def inRange (price : UInt64) : Bool := 2499 <= price && price <= 2501

@[noinline] def plan (row out : Ptr) : SolanaM Unit := do
  let kind ← loadU64 row 0
  SolanaM.require (kind <= 1 && (← loadU64 row 8) <= 1 && (← loadU64 row 32) <= 2 &&
    (← loadU64 row 88) <= 1) Err.invalidInstructionData
  SolanaM.require (inRange (← loadU64 row 40) && inRange (← loadU64 row 48) &&
    inRange (← loadU64 row 56)) Err.invalidInstructionData
  storeU64 out 72 0
  storeU64 out 80 0
  if kind == 0 then
    consider row out 2 0 0
    consider row out 0 2 0
    consider row out 0 0 2
  consider row out 1 1 0
  if kind == 0 then
    consider row out 1 0 1
    consider row out 0 1 1
  SolanaM.require ((← loadU64 out 72) == 1) 7003
  SolanaM.require ((← loadU64 row 88) == 0 || (← loadU64 out 0) == 0) 7002

def entry (input : Ptr) : SolanaM Unit := do
  let (ix, _) ← Input.parse0 input
  SolanaM.require (ix.len == 104) Err.invalidInstructionData
  let out ← stackAlloc 88
  plan ix.ptr out
  sysSetReturnData out 72

end Pilot.Select
