import CollectCost

namespace Program.CollectLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge

/-! Reclassify the charge within one ledger. No token moves here. -/
def move (l atoms : Ptr) : SolanaM Unit := do
  let active ← loadU64 l 44
  let fees ← loadU64 l 52
  let settlement ← loadU64 l 60
  SolanaM.require (atoms <= active && active <= 1000000000000000 &&
    fees <= 1000000000000000-active && settlement <= 1000000000000000-active-fees) 6013
  storeU64 l 44 (active-atoms)
  storeU64 l 60 (settlement+atoms)

def Enough (s : SvmState) (l : Ptr) (n : Nat) :=
  n ≤ (s.readU64 (l+44)).toNat ∧
  (s.readU64 (l+44)).toNat + (s.readU64 (l+52)).toNat +
    (s.readU64 (l+60)).toNat ≤ 1000000000000000

instance (s : SvmState) (l : Ptr) (n : Nat) : Decidable (Enough s l n) := by
  unfold Enough
  infer_instance

def change (s : SvmState) (l atoms : Ptr) :=
  (s.writeU64 (l+44) (s.readU64 (l+44) - atoms)).writeU64 (l+60) (s.readU64 (l+60) + atoms)

structure Shift (s t : SvmState) (l : Ptr) (n : Nat) : Prop where
  active : (t.readU64 (l+44)).toNat + n = (s.readU64 (l+44)).toNat
  stable : t.readU64 (l+52) = s.readU64 (l+52)
  settlement : (t.readU64 (l+60)).toNat = (s.readU64 (l+60)).toNat + n
  keep : ∀ j : Ptr, (j.toNat < l.toNat+44 ∨ l.toNat+52 ≤ j.toNat) →
    (j.toNat < l.toNat+60 ∨ l.toNat+68 ≤ j.toNat) → t.mem j = s.mem j
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {s t : SvmState} {l atoms : Ptr}

theorem guardEq (a f v n : UInt64) :
    (n <= a && a <= 1000000000000000 && f <= 1000000000000000-a &&
      v <= 1000000000000000-a-f) = true ↔
    n.toNat ≤ a.toNat ∧ a.toNat + f.toNat + v.toNat ≤ 1000000000000000 := by
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,
    show (1000000000000000 : UInt64).toNat = 1000000000000000 by rfl]
  have num : (1000000000000000 : UInt64).toNat = 1000000000000000 := rfl
  by_cases h : a ≤ 1000000000000000
  · rw [UInt64.toNat_sub_of_le _ _ h]
    by_cases g : f ≤ 1000000000000000-a
    · rw [UInt64.toNat_sub_of_le _ _ g,UInt64.toNat_sub_of_le _ _ h]
      omega
    · rw [UInt64.le_iff_toNat_le,UInt64.toNat_sub_of_le _ _ h] at g
      omega
  · rw [UInt64.le_iff_toNat_le] at h
    omega

theorem run (s : SvmState) (l atoms : Ptr) :
    if Enough s l atoms.toNat then move l atoms s = .ok () (change s l atoms)
    else move l atoms s = .err 6013 s := by
  simp only [move,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,SolanaM.require,
    guardEq,Enough,storeU64,rawStoreU64,change]
  split <;> rfl

theorem step (room : l.toNat+68 ≤ 2^64) (ok : Enough s l atoms.toNat) :
    ∃ t, move l atoms s = .ok () t ∧ Shift s t l atoms.toNat := by
  have a : (l+44).toNat = l.toNat+44 := u64_add_ofNat_toNat_noWrap (k := 44) (by omega)
  have f : (l+52).toNat = l.toNat+52 := u64_add_ofNat_toNat_noWrap (k := 52) (by omega)
  have v : (l+60).toNat = l.toNat+60 := u64_add_ofNat_toNat_noWrap (k := 60) (by omega)
  have yes := run s l atoms
  rw [ite_eq_left ok] at yes
  obtain ⟨cap,lim⟩ := ok
  refine ⟨_,yes,?_,?_,?_,?_,rfl,rfl⟩
  · rw [change,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same,UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr cap)]
    omega
  · rw [change,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega)]
  · rw [change,SvmState.readU64_writeU64_same,UInt64.toNat_add,Nat.mod_eq_of_lt (by omega)]
  · intro j ex far
    rw [change,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

end Program.CollectLedger
