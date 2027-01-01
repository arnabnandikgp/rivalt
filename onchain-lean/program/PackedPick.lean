import PlaceExit

/-! Select the requested row of an authenticated packed page. Creation
returns zero for a new logical record. A lookup returns its live data
offset, including for a terminal record awaiting parent policy checks. -/
namespace Program.PackedPick
open LeanSVM

def blank (row remaining : Ptr) : SolanaM Unit := do
  if _done : remaining = 0 then pure ()
  else
    SolanaM.require ((← loadU8 row (remaining-1)) == 0) 6012
    blank row (remaining-1)
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun eq => _done (UInt64.toNat_inj.mp (by rw [eq];rfl))
  change (remaining-1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp;omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp;omega)

@[noinline] def choose (row tail id : Ptr) (live create : Bool) : SolanaM Ptr := do
  let status ← loadU8 tail 56
  SolanaM.require (1 <= status && status <= 4 && (status == 1) == live) 6025
  let old ← loadU64 row 42
  if create then
    SolanaM.require (status != 1) 6011
    SolanaM.require (old < id) 6025
    return 0
  else
    SolanaM.require (old == id) 6025
    return tail

@[noinline] def occupied (page row i id : Ptr) (live create : Bool) : SolanaM Ptr := do
  let tail ← PackedRead.fields row
  PackedRead.identity page row i
  choose row tail id live create

@[noinline] def pick (page i id : Ptr) (create : Bool) : SolanaM Ptr := do
  let number ← loadU8 page 106
  SolanaM.require (number < 2 && i < 16 && id >= 64 &&
    (id &&& 63) == number.toUInt64*16 + i) 6025
  let mask := (← loadU16 page 107).toUInt64
  let live := ((mask >>> i) &&& 1) != 0
  let row := page + 109 + i*390
  if (← loadU64 row 0) == 0 then
    SolanaM.require (!live) 6012
    blank row 390
    SolanaM.require create 6025
    return 0
  else
    occupied page row i id live create

end Program.PackedPick
