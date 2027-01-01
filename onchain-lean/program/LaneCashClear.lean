import LaneCashOriginal

namespace Program.LaneCashClear
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open OwnerProof (emptyLeg blockTest allBlocks free)
variable {s : SvmState} {a : Accounts} {p m b : Ptr} {i n : Nat} {x cap : Raw}

theorem checkLeg (s : SvmState) (p : Ptr) :
    LaneCashGuard.clearLeg p s = (if emptyLeg s p then .ok () s else .err 6014 s) := by
  simp only [LaneCashGuard.clearLeg,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
    SolanaM.require,emptyLeg]
  split <;> rename_i h <;> simp only [h,Bool.false_eq_true,ite_true,ite_false] <;> rfl

def test (s : SvmState) (b : Bool) : SvmStep Unit := if b then .ok () s else .err 6014 s

theorem both {s : SvmState} {f : SolanaM Unit} {k : Unit → SolanaM Unit} {a b : Bool}
    (ha : f s = test s a) (hb : k () s = test s b) :
    (f >>= k) s = test s (a && b) := by
  simp only [Bind.bind,SolanaM.bind,ha]
  cases a <;> simp [test] at hb ⊢
  exact hb

theorem guarded {s : SvmState} (p : Prop) [Decidable p] {f : SolanaM Unit} {b : Bool}
    (hb : f s = test s b) :
    (if p then (pure () : SolanaM Unit) else f) s = test s (decide p || b) := by
  by_cases h : p
  · simp [h]; rfl
  · simp [h,hb]

theorem scan (s : SvmState) (p n i : Ptr) :
    LaneCashGuard.block p n i s = test s (blockTest s p n i) := by
  unfold LaneCashGuard.block blockTest
  apply guarded
  apply both (a := emptyLeg s p) (checkLeg s p)
  apply guarded
  apply both (a := emptyLeg s (p+96)) (checkLeg s (p+96))
  apply guarded
  apply both (a := emptyLeg s (p+192)) (checkLeg s (p+192))
  apply guarded
  exact checkLeg s (p+288)

theorem checkMargin (s : SvmState) (m : Ptr) (n : Ptr)
    (count : (s.readU32 (m+150)).toUInt64 = n) (cap : n ≤ 16) :
    LaneCashGuard.checkRoot m s = test s (free s m n && allBlocks s m n) := by
  have blocks :
      (do LaneCashGuard.block (m+154) n 0
          LaneCashGuard.block (m+538) n 4
          LaneCashGuard.block (m+922) n 8
          LaneCashGuard.block (m+1306) n 12 : SolanaM Unit) s =
        test s (allBlocks s m n) := by
    unfold allBlocks
    apply both (scan s _ _ _)
    apply both (scan s _ _ _)
    apply both (scan s _ _ _)
    exact scan s _ _ _
  unfold LaneCashGuard.checkRoot
  simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,count,Owner.check,cap,decide_true,
    SolanaM.require,ite_true,SolanaM.pure,loadU64,rawLoadU64]
  by_cases h : free s m n = true
  · rw [h,Bool.true_and]
    unfold free at h
    simp only [h,ite_true,SolanaM.pure]
    exact blocks
  · rw [Bool.eq_false_iff.mpr h,Bool.false_and]
    unfold free at h
    simp only [h,Bool.false_eq_true,ite_false]
    rfl

theorem clear (im : OwnerProof.MarginImage s m x) :
    LaneCashGuard.checkRoot m s = if Venue.Owner.clear x then .ok () s else .err 6014 s := by
  let n := (s.readU32 (m+150)).toUInt64
  have count : n.toNat = read x.data 150 4 := by simp only [n,UInt32.toNat_toUInt64,im.count]
  have cap : n ≤ 16 := UInt64.le_iff_toNat_le.mpr (count ▸ im.capacity)
  have eq := OwnerProof.clearMarginOutcome im
  rw [OwnerProof.checkMargin s m n rfl cap,OwnerProof.test] at eq
  rw [checkMargin s m n rfl cap,test]
  split <;> split <;> grind only

end Program.LaneCashClear
