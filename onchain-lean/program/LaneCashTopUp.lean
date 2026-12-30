import LaneCashDeposit

namespace Program.LaneCashTopUp
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts money Request)
open LaneCashPlan (Plan topUp)
open LaneCashProvisional (root)
open LaneCashMove (Funds deposit)
open LaneCashHealth (funded)
open LaneEndField (same)
open LaneEndSigns (wordNat)
open LaneCashDeposit (credit valid positionAfter)
open LaneCashProvision (Original)
open OwnerDual (Both)
variable {s t : SvmState} {ctx m ip r n keyPtr : Ptr} {a : Accounts} {f : Funds} {rows : List Raw}
    {req : Request} {D : CollectPoolLocator.Layout} {e : Governance.Env}

theorem rule (a : Accounts) (n : Ptr) :
    Transfer.allowed Custody.limit (word a.margin 83) (word a.position 45) n ↔ valid a n := by
  rw [Transfer.allowed_iff,wordNat,wordNat]
  rfl

theorem action (h : Original D s ctx m ip r keyPtr a) (n : Ptr) :
    (valid a n ∧ ∃ t, Owner.move (m+83) (ip+45) n s = .ok () t ∧ t.stackSp = s.stackSp ∧
      Both s t m ip (root a (topUp a (credit a n))).data (positionAfter a n).data) ∨
    (¬valid a n ∧ Owner.move (m+83) (ip+45) n s = .err 6009 s) := by
  have sm := h.shape.margin
  have sp := h.shape.position
  have src : s.readU64 (m+83) = word a.margin 83 := OwnerRead.wordAt h.margin 83 (by omega)
  have dst : s.readU64 (ip+45) = word a.position 45 := OwnerRead.wordAt h.position 45 (by omega)
  rw [OwnerProof.moveStep,src,dst,Transfer.move]
  by_cases ok : valid a n
  · rw [ite_eq_left ((rule a n).mpr ok)]
    obtain ⟨_,_,mid,key,_,_⟩ := h.bounds
    have im := OwnerDual.start h.margin h.position (by omega)
    let free := word a.margin 83 - n
    let cash := word a.position 45 + n
    have left := OwnerDual.leftStep im (StoreImage.word im.left 83 free (by omega))
      (length64 _ _ _ (by omega))
    have right := OwnerDual.rightStep left (StoreImage.word left.right 45 cash (by omega))
      (length64 _ _ _ (by omega))
    have le : n ≤ word a.margin 83 := by rw [UInt64.le_iff_toNat_le,wordNat];exact ok.2.1
    have lim : (credit a n).cash < 2^64 := Nat.lt_of_le_of_lt ok.2.2.2 (by decide)
    have srcVal : free.toNat = (credit a n).free := by
      unfold free
      rw [UInt64.toNat_sub_of_le _ _ le,wordNat];rfl
    have dstVal : cash.toNat = (credit a n).cash := by
      unfold cash
      rw [UInt64.toNat_add,wordNat]
      exact Nat.mod_eq_of_lt lim
    rw [write64,write64,srcVal,dstVal] at right
    exact Or.inl ⟨ok,_,rfl,rfl,right⟩
  · rw [ite_eq_right (mt (rule a n).mp ok)]
    exact Or.inr ⟨ok,rfl⟩

theorem model (dir : req.into = true) (amount : req.amount = n.toNat) :
    LaneCashPlan.plan e a rows req = some (topUp a f) ↔ deposit (money a) n.toNat = some f := by
  constructor
  · intro ok
    rcases LaneCashSelection.decision.mp ok with ⟨_,y,accept,eq⟩|⟨bad,_⟩
    · have same : y = f := congrArg Plan.after eq
      rw [amount,same] at accept
      exact accept
    · simp [dir] at bad
  · intro ok
    exact LaneCashSelection.decision.mpr (Or.inl ⟨dir,f,by rw [amount];exact ok,rfl⟩)

theorem unavailable (dir : req.into = true) (amount : req.amount = n.toNat)
    (bad : ¬valid a n ∨ ¬funded (credit a n).cash (money a).fraction) :
    LaneCashPlan.plan e a rows req = none := by
  cases op : LaneCashPlan.plan e a rows req with
  | none => rfl
  | some p =>
    rcases LaneCashSelection.decision.mp op with ⟨_,_,ok,_⟩|⟨no,_⟩
    · rw [amount] at ok
      obtain ⟨yes,enough,_⟩ := LaneCashDeposit.model.mp ok
      exact False.elim (bad.elim (· yes) (· enough))
    · simp [dir] at no

end Program.LaneCashTopUp
