import OrderRefund

namespace Program.OrderWrites
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr ownerPtr)
open GovernInput (Frame)
open OrderRefund (settle)
variable {s t : SvmState} {x y : Ptr}

/-- The payer may itself contain data. None of it lies in the destination word. -/
structure Regions (s : SvmState) (x y : Ptr) : Prop where
  lo : s.stackSp.toNat ≤ x.toNat
  apart : x.toNat+88 ≤ y.toNat
  room : y.toNat+96 ≤ 2^64

structure Written (s u : SvmState) (x y total : Ptr) : Prop where
  paid : u.readU64 (x+72) = total
  retired : ∀ z : Ptr, y.toNat+40 ≤ z.toNat → z.toNat < y.toNat+88 → u.mem z = 0
  sentinel : u.readU64 (dataPtr y) = 0xffffffffffffffff
  kept : ∀ z : Ptr, s.stackSp.toNat ≤ z.toNat →
    (z.toNat < x.toNat+72 ∨ x.toNat+80 ≤ z.toNat) →
    (z.toNat < y.toNat+40 ∨ y.toNat+96 ≤ z.toNat) → u.mem z = s.mem z
  quiet : traceOf u = traceOf s

theorem untouched (m : SvmState) (base z : Ptr) (fit : base.toNat+48 ≤ 2^64)
    (outside : z.toNat < base.toNat ∨ base.toNat+48 ≤ z.toNat) :
    memFillBytes m.mem base 0 48 z = m.mem z := by
  have b := UInt64.toNat_lt base
  have d := UInt64.toNat_lt z
  have no : ¬(z-base).toNat < 48 := by
    rw [UInt64.toNat_sub]
    rcases outside with left | right
    · rw [Nat.mod_eq_of_lt (by omega)]
      omega
    · rw [Nat.mod_eq_sub_mod (by omega),Nat.mod_eq_of_lt (by omega)]
      omega
  exact ite_eq_right no

theorem stores (r : Regions s x y) (f : Frame s t 128) (v : Ptr) :
    Written s (settle t x y v) x y v := by
  have lo := r.lo
  have fit := r.room
  have apart := r.apart
  have base : (ownerPtr y).toNat = y.toNat+40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have bal : (x+72).toNat = x.toNat+72 := u64_add_ofNat_toNat_noWrap (k := 72) (by omega)
  have endAt : (dataPtr y).toNat = y.toNat+88 := u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  let w := t.writeU64 (x+72) v
  let z := w.writeU64 (dataPtr y) 0xffffffffffffffff
  have keep (j : Ptr) (out : j.toNat < y.toNat+40 ∨ y.toNat+88 ≤ j.toNat) :
      (settle t x y v).mem j = z.mem j := untouched z (ownerPtr y) j (by omega) (by omega)
  constructor
  · have same : (settle t x y v).readU64 (x+72) = w.readU64 (x+72) := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      intro j h1 h2
      rw [keep j (by omega)]
      exact MemBytes.writeU64_mem_outside w _ _ _ (by omega) (by omega)
    exact same.trans (MemBytes.readU64_writeU64_self ..)
  · intro j h1 h2
    have yes : (j-ownerPtr y).toNat < 48 := by
      rw [UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le];omega)]
      omega
    exact ite_eq_left yes
  · have same : (settle t x y v).readU64 (dataPtr y) = z.readU64 (dataPtr y) := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      exact fun j _ _ => keep j (by omega)
    exact same.trans (MemBytes.readU64_writeU64_self ..)
  · intro j high one two
    rw [keep j (by omega)]
    unfold z w
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
    exact f.keep j high
  · exact f.trace

end Program.OrderWrites
