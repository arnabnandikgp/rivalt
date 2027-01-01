import LaneEndPay

namespace Program.LaneEnd
open LeanSVM Owner

@[noinline] def eligible (m l p : Ptr) (keep : Bool) : SolanaM Unit := do
  let slots := (← loadU32 m 150).toUInt64
  SolanaM.require ((← loadU64 l 150) == 0 && (← loadU64 m (154 + 96*slots)) == 0) 6012
  if keep then
    SolanaM.require ((← loadU64 p 57) == 0 && (← loadU64 p 65) == 0 &&
      (← loadU64 p 73) == 0 && (← loadU64 p 81) == 0 && (← loadU64 p 89) == 0 &&
      (← loadU64 p 137) == 0 && (← loadU32 p 145) == 0) 6012
    let t ← loadU64 p 105
    let f ← loadU64 p 121
    SolanaM.require (t < 0x8000000000000000 && f < 0x8000000000000000 &&
      (t != 0 || f != 0 || (← loadU64 p 97) != 0 || (← loadU64 p 113) != 0) &&
      ((← loadU8 l 190) == 1 || (← loadU64 p 45) != 0 || (← loadU64 p 149) != 0)) 6012
  else
    clearLeg (p+53)

@[noinline] def advance (b m l p : Ptr) (keep : Bool) : SolanaM Unit := do
  if (← loadU8 l 190) == 1 then
    let limit ← loadU64 l 142
    let assigned ← loadU64 b 60
    SolanaM.require (limit <= assigned) 6010
    bump b 68
    storeU64 b 60 (assigned-limit)
  if keep then
    storeU8 l 190 2
    storeU64 l 142 0
  else
    let children ← loadU16 m 99
    SolanaM.require (children > 0) 6010
    storeU16 m 99 (children-1)
    storeU8 l 190 0
    storeU8 p 44 1
    bump p 129
  bump m 101
  bump l 158
  bump l 166

@[noinline] def logBudget (b m lane : Ptr) : SolanaM Unit := do
  let l := AccountView.dataPtr lane
  let buf ← stackAlloc 184
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 166
  storeU64 e 0 0xb662c603ab6b79d6
  storeU8 e 8 7
  storeU64 e 9 (← getClockSlot)
  memcpy (e+17) (m+10) 32
  memcpy (e+49) (l+42) 4
  memcpy (e+53) (AccountView.keyPtr lane) 32
  memcpy (e+85) (l+46) 32
  storeU64 e 117 (← loadU64 l 166)
  storeU64 e 125 (← loadU64 b 52)
  storeU8 e 133 (← loadU8 l 190)
  storeU64 e 134 (← loadU64 l 142)
  storeU64 e 142 (← loadU64 l 150)
  storeU64 e 150 0
  storeU64 e 158 (← loadU64 b 60)
  sysLogData buf 1

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,budget,reg,ma,lane,pos,ix,pid) ← Input.parse6 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let tag ← loadU64 ix.ptr 0
  let keep := tag == 0xecbaac749b9b49eb
  check (keep || tag == 0xff2fda96cf61de1f)
  LaneEndAccess.prepare o budget reg ma lane pos pid
  let b := AccountView.dataPtr budget
  let m := AccountView.dataPtr ma
  let l := AccountView.dataPtr lane
  let p := AccountView.dataPtr pos
  eligible m l p keep
  LaneEndPay.release ma pos (count-6) pid
  let amount ← loadU64 p 45
  if amount > 0 then move (p+45) (m+83) amount
  advance b m l p keep
  if amount > 0 then emit ma pos ma amount 2
  logBudget b m lane

end Program.LaneEnd
