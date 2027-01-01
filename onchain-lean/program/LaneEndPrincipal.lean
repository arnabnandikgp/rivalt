import LaneEndPayment

namespace Program.LaneEndPrincipal
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire LaneEndCredit
variable {s t : SvmState} {m l amount : Ptr} {ma cash : Raw}

open LaneEndSigns

def move (m p : Ptr) : SolanaM Unit := do
  let amount ← loadU64 p 45
  if amount > 0 then Owner.move (p+45) (m+83) amount

def root (ma pos : Raw) := read ma.data 83 8 + read pos.data 45 8

def allowed (ma pos : Raw) := read pos.data 45 8 = 0 ∨ root ma pos ≤ limit

def out (s : SvmState) (m p : Ptr) (ma pos : Raw) :=
  (s.writeU64 (p+45) 0).writeU64 (m+83) (UInt64.ofNat (root ma pos))

theorem transfer (ma pos : Raw) (nz : 0 < read pos.data 45 8) :
    Transfer.move Custody.limit (word pos 45) (word ma 83) (word pos 45) =
      if root ma pos ≤ limit then some (0,UInt64.ofNat (root ma pos)) else none := by
  have cap : Custody.limit.toNat = limit := rfl
  split
  · rename_i yes
    have room : root ma pos < 2^64 := by unfold limit at yes;omega
    rw [Transfer.move_iff,UInt64.toNat_zero,wordNat,wordNat,UInt64.toNat_ofNat',
      Nat.mod_eq_of_lt room,cap]
    unfold root at *
    omega
  · rename_i no
    cases step : Transfer.move Custody.limit (word pos 45) (word ma 83) (word pos 45) with
    | none => rfl
    | some pair =>
      obtain ⟨x,y⟩ := pair
      rw [Transfer.move_iff,cap,wordNat,wordNat] at step
      unfold root at no
      omega

variable {p : Ptr} {pos : Raw}
    (im : OwnerDual.Both s s m p ma.data pos.data)
    (ms : ma.data.length = 1698) (ps : pos.data.length = 157)
include im ms ps

theorem step :
    move m p s = if read pos.data 45 8 = 0 then .ok () s
      else if root ma pos ≤ limit then .ok () (out s m p ma pos) else .err 6009 s := by
  have a : s.readU64 (p+45) = word pos 45 := OwnerRead.wordAt im.right 45 (by omega)
  have b : s.readU64 (m+83) = word ma 83 := OwnerRead.wordAt im.left 83 (by omega)
  simp only [move,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,a,gt_iff_lt,
    UInt64.lt_iff_toNat_lt,UInt64.toNat_zero,wordNat]
  by_cases z : read pos.data 45 8 = 0
  · rw [z];rfl
  have nz := Nat.pos_of_ne_zero z
  rw [ite_eq_left nz,ite_eq_right z,OwnerProof.moveStep,a,b,transfer ma pos nz]
  by_cases bound : root ma pos ≤ limit <;> simp only [bound,ite_true,ite_false] <;> rfl

theorem written :
    OwnerDual.Both s (out s m p ma pos) m p
      (write64 ma.data 83 (UInt64.ofNat (root ma pos))) (write64 pos.data 45 0) := by
  have r := OwnerDual.rightStep im (StoreImage.word im.right 45 0 (by omega)) (length64 _ _ _ (by omega))
  exact OwnerDual.leftStep r (StoreImage.word r.left 83 _ (by omega)) (length64 _ _ _ (by omega))

theorem receipt :
    (allowed ma pos ∧ ∃ post, move m p s = .ok () post ∧
      OwnerDual.Both s post m p (set ma 83 8 (root ma pos)).data (set pos 45 8 0).data) ∨
    (¬allowed ma pos ∧ move m p s = .err 6009 s) := by
  rw [step im ms ps]
  by_cases empty : read pos.data 45 8 = 0
  · rw [ite_eq_left empty]
    have asRead : s.readU64 (m+83) = word ma 83 := OwnerRead.wordAt im.left 83 (by omega)
    have zero : s.readU64 (p+45) = 0 :=
      (OwnerRead.wordAt im.right 45 (by omega)).trans ((wordZero pos 45).mpr empty)
    have one := CashLedger.same im.left 83 (by omega) asRead
    have two := CashLedger.same im.right 45 (by omega) zero
    rw [write64,wordNat] at one
    rw [write64,UInt64.toNat_zero] at two
    left
    refine ⟨.inl empty,s,rfl,?_⟩
    simp only [LaneEndWire.set,root,empty,Nat.add_zero,one,two]
    exact im
  rw [ite_eq_right empty]
  by_cases yes : root ma pos ≤ limit
  · rw [ite_eq_left yes]
    left
    refine ⟨.inr yes,_,rfl,?_⟩
    have image := written im ms ps
    have room : root ma pos < 2^64 := by unfold limit at yes;omega
    rw [write64,write64,UInt64.toNat_ofNat',Nat.mod_eq_of_lt room,UInt64.toNat_zero] at image
    exact image
  · rw [ite_eq_right yes]
    exact .inr ⟨fun ok => yes (ok.resolve_left empty),rfl⟩

end Program.LaneEndPrincipal
