import LaneCashDistinct

namespace Program.LaneCashWitnesses
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (bound)
open CollectSequence (bind refused)
open GovernInput (Frame)
open LaneCashSerial (Input)
open LaneCashMigrated (clear)
open BankWithdrawalCursor (marker)
open LaneCashScan (markers safe scan)
open LaneCashDistinct (fold outcome)
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
    {i used : Nat} {k : Key} {h : Input s p len xs keys} {x y : Raw} {tags : List UInt8}

def answer (s : SvmState) (xs : List SerializedAccSpec) : SvmStep Ptr :=
  let tags := markers xs 8 (xs.length-9)
  if tags.all safe then
    if xs.length ≤ 73 then outcome s (fold tags 0)
    else .err 6011 s
  else .err 2040 s

theorem numbers (im : BankObserved.Input s p xs len) (lo : 9 ≤ xs.length) :
    (UInt64.ofNat xs.length-9).toNat = xs.length-9 ∧
    (UInt64.ofNat xs.length ≤ 73 ↔ xs.length ≤ 73) := by
  have nine : (9:Ptr).toNat = 9 := rfl
  have width : (UInt64.ofNat xs.length).toNat = xs.length := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt im.wire.lenLt64]
  rw [UInt64.toNat_sub_of_le _ 9 (UInt64.le_iff_toNat_le.mpr (by omega)),nine,width,
    UInt64.le_iff_toNat_le,width,show (73:Ptr).toNat = 73 by rfl]
  exact ⟨rfl,Iff.rfl⟩

theorem decision (im : BankObserved.Input s p xs len) (lo : 9 ≤ xs.length) (fr : Frame s t used) :
    LaneCashGuard.witnesses (accPtr p xs 8) (UInt64.ofNat xs.length) t = answer t xs := by
  obtain ⟨eq,bound⟩ := numbers im lo
  have high : 8+(xs.length-9) < xs.length := by omega
  have scanOp := scan im fr high eq
  rw [LaneCashGuard.witnesses,answer]
  split
  · next safe =>
      rw [ite_eq_left safe] at scanOp
      rw [bind scanOp]
      split
      · next cap =>
          have ok : SolanaM.require (decide (UInt64.ofNat xs.length ≤ 73)) 6011 t = .ok () t := by
            rw [decide_eq_true (bound.mpr cap)]
            rfl
          rw [bind ok,LaneCashDistinct.unique im fr high eq]
      · next cap =>
          have bad : SolanaM.require (decide (UInt64.ofNat xs.length ≤ 73)) 6011 t = .err 6011 t := by
            rw [decide_eq_false (mt bound.mp cap)]
            rfl
          exact refused bad _
  · next badKey =>
      rw [ite_eq_right badKey] at scanOp
      exact refused scanOp _

theorem clear (all : ∀ x ∈ tags, x = 255) : tags.all safe = true ∧ fold tags 0 = some 0 := by
  induction tags with
  | nil => exact ⟨rfl,rfl⟩
  | cons x xs ih =>
    have head := all x (List.mem_cons_self ..)
    obtain ⟨yes,done⟩ := ih (fun y mem => all y (List.mem_cons_of_mem _ mem))
    subst x
    rw [List.all_cons,yes,fold]
    exact ⟨rfl,done⟩

theorem original (h : Input s p len xs keys) (fr : Frame s t used) :
    LaneCashGuard.witnesses (accPtr p xs 8) (UInt64.ofNat xs.length) t =
      if xs.length ≤ 73 then .ok 0 t else .err 6011 t := by
  have original : ∀ x ∈ markers xs 8 (xs.length-9), x = 255 := by
    intro x mem
    obtain ⟨i,idx,rfl⟩ := List.mem_map.mp mem
    obtain ⟨k,lt,rfl⟩ := List.mem_range'.mp idx
    simp only [Nat.one_mul]
    rw [marker,h.witness.original _ (by omega)]
    rfl
  obtain ⟨yes,done⟩ := clear original
  rw [decision h.wire h.enough fr,answer]
  rw [ite_eq_left yes,done]
  rfl

end Program.LaneCashWitnesses
