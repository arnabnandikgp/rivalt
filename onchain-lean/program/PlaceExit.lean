import PlaceNotify

/-! Exit checks for a placement with no previous indexed tick. The movement
log precedes completion of the dynamic account set. The sequence and nonce
writes below are observable only on success. -/
namespace Program.PlaceExit
open LeanSVM

@[noinline] def movement (record next : Ptr) : SolanaM Unit := do
  let p ← stackAlloc 112
  Owner.seed p 0 (p+16) 89
  storeU64 (p+16) 0 0x69ba7d4503072022
  storeU8 (p+16) 8 7
  memcpy (p+16+9) (record+42) 32
  memcpy (p+16+41) (record+75) 6
  memcpy (p+16+47) (record+10) 32
  storeU64 (p+16) 79 next
  storeU16 (p+16) 87 0
  sysLogData p 1

@[noinline] def counters (ma r seq parent nonce : Ptr) (complete : Bool) : SolanaM Unit := do
  SolanaM.require complete 6028
  SolanaM.require (seq != 0xffffffffffffffff && parent != 0xffffffffffffffff &&
    nonce != 0xffffffffffffffff) 6010
  storeU64 r 108 (seq+1)
  storeU64 ma 101 (parent+1)
  storeU64 r 116 (nonce+1)

@[noinline] def finish (ma r : Ptr) (packed complete : Bool) : SolanaM Unit := do
  let seq ← loadU64 r 108
  let parent ← loadU64 ma 101
  let nonce ← loadU64 r 116
  if packed then
    SolanaM.require (seq != 0xffffffffffffffff) 6010
    movement r (seq+1)
  counters ma r seq parent nonce complete

end Program.PlaceExit
