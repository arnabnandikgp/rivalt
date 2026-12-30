import CashProjection

namespace Program.CashFlat
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded OwnerProof

/-! Reuse the owner emptiness proof for the portfolio selector.
Session admission is separate and precedes this scan. -/
def flag (b : Bool) : Ptr := if b then 1 else 0

theorem leg (s : SvmState) (p : Ptr) :
    Cash.flatLeg p s = .ok (flag (emptyLeg s p)) s := rfl

theorem stop {s : SvmState} (p : Prop) [Decidable p] {f : SolanaM UInt64} {b : Bool}
    (ok : f s = .ok (flag b) s) :
    (if p then (pure 1 : SolanaM UInt64) else f) s = .ok (flag (decide p || b)) s := by
  by_cases h : p
  · simp [h,flag]
  · simp [h,ok]

theorem next {s : SvmState} {f g : SolanaM UInt64} {a b : Bool}
    (first : f s = .ok (flag a) s) (last : g s = .ok (flag b) s) :
    (do if (← f) == 0 then return 0
        g : SolanaM UInt64) s = .ok (flag (a && b)) s := by
  simp only [Bind.bind,SolanaM.bind,first]
  cases a <;> simp [flag] <;> first | rfl | exact last

theorem block (s : SvmState) (p n i : Ptr) :
    Cash.flatBlock p n i s = .ok (flag (blockTest s p n i)) s := by
  unfold Cash.flatBlock blockTest
  apply stop
  apply next (leg s _)
  apply stop
  apply next (leg s _)
  apply stop
  apply next (leg s _)
  apply stop
  exact leg s _

theorem scan (s : SvmState) (m n : Ptr) :
    Cash.flat m n s = .ok (flag (s.readU64 (m+91) == 0 && allBlocks s m n)) s := by
  simp only [Cash.flat,Bind.bind,SolanaM.bind,loadU64,rawLoadU64]
  by_cases zero : s.readU64 (m+91) = 0
  · simp only [zero,bne_self_eq_false,Bool.false_eq_true,ite_false,beq_self_eq_true,Bool.true_and]
    exact next (block s (m+154) n 0) (next (block s (m+538) n 4)
      (next (block s (m+922) n 8) (block s (m+1306) n 12)))
  · simp [zero,flag]

theorem decision {s : SvmState} {m : Ptr} {a : Raw} (im : MarginImage s m a)
    (session : word a (154+96*Wire.read a.data 150 4) = 0) :
    Cash.flat m (s.readU32 (m+150)).toUInt64 s = .ok (flag (Venue.Owner.clear a)) s := by
  let n := (s.readU32 (m+150)).toUInt64
  have cnt : n.toNat = Wire.read a.data 150 4 := by simp only [n,UInt32.toNat_toUInt64,im.count]
  have cap : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (cnt ▸ im.capacity)
  have eq := (checkMargin s m n rfl cap).symm.trans (clearMarginOutcome im)
  simp only [test,free,n,im.session,session,beq_self_eq_true,Bool.and_true] at eq
  rw [scan]
  unfold flag
  split at eq <;> split at eq <;> simp_all only [Bool.eq_false_iff.symm] <;> contradiction

theorem clear (a : Raw) : Venue.Owner.clear a = true ↔ CashDecoded.Clear a := by
  simp only [Venue.Owner.clear,CashDecoded.Clear,Nat.mul_comm (Wire.read a.data 150 4),
    Bool.and_eq_true,beq_iff_eq,and_assoc]

end Program.CashFlat
