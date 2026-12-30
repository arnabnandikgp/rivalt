import OrderStart

/-! Read only live rows when reconciling a sibling page. Row fields
after the signed candidate list have variable offsets. -/
namespace Program.PackedRead
open LeanSVM

@[noinline] def fields (row : Ptr) : SolanaM Ptr := do
  SolanaM.require ((← loadU64 row 0) != 0) 6012
  SolanaM.require ((← loadU64 row 0) == 0x68becf5a2b41977d) 6004
  SolanaM.require ((← loadU8 row 152) <= 1 && (← loadU8 row 153) <= 1 &&
    (← loadU8 row 154) <= 1 && (← loadU8 row 155) <= 1) 6004
  let n ← loadU32 row 197
  SolanaM.require (n <= 3) 6004
  return row + 201 + n.toUInt64*44

@[noinline] def identity (page row i : Ptr) : SolanaM Unit := do
  requireKeyEq (row+10) (page+10) 6025
  requireKeyEq (row+50) (page+42) 6025
  SolanaM.require ((← loadU8 row 8) == 7 && (← loadU8 row 9) == (← loadU8 page 9)) 6025
  let id ← loadU64 row 42
  let number ← loadU8 page 106
  SolanaM.require (id >= 64 && (id &&& 63) == number.toUInt64*16 + i) 6025

@[noinline] def amount (tail : Ptr) : SolanaM Ptr := do
  let lots ← loadU64 tail 16
  let initial ← loadU64 tail 24
  let left ← loadU64 tail 32
  let risk ← loadU64 tail 40
  let fee ← loadU64 tail 48
  SolanaM.require ((← loadU8 tail 56) == 1 && 0 < left && left <= lots && risk <= initial) 6025
  SolanaM.require (fee <= 0xffffffffffffffff-risk) 6010
  return risk+fee

@[noinline] def active (page i : Ptr) : SolanaM Ptr := do
  let row := page + 109 + i*390
  let tail ← fields row
  identity page row i
  amount tail

def scan (page pos mask remaining count held : Ptr) : SolanaM Unit := do
  if _done : remaining = 0 then
    SolanaM.require (count == (← loadU32 pos 145).toUInt64 && held == (← loadU64 pos 137)) 6012
  else
    if (mask &&& 1) == 0 then
      scan page pos (mask >>> 1) (remaining-1) count held
    else
      let reserve ← active page (16-remaining)
      SolanaM.require (reserve <= 0xffffffffffffffff-held) 6010
      scan page pos (mask >>> 1) (remaining-1) (count+1) (held+reserve)
termination_by remaining.toNat
decreasing_by
  all_goals
    have nz : remaining.toNat ≠ 0 := fun eq => _done (UInt64.toNat_inj.mp (by rw [eq];rfl))
    change (remaining-1).toNat < remaining.toNat
    rw [UInt64.toNat_sub_of_le]
    · simp;omega
    · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

end Program.PackedRead
