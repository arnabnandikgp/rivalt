import PlacementRoute

namespace Program.PlacementAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementRoute (margin selected commit headers)
open PlacementEntry (access)
open CollectSequence (bind refused)
open MakerRoute (countEq)
variable {s t : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {ma : Raw} {packed : Bool}

def Allowed (depth size : Nat) (ma : Raw) (packed : Bool) :=
  depth = 1 ∧ size ≤ 74 ∧ ((packed = true ∧ byte ma 78 = 0) ∨ (packed = false ∧ byte ma 78 = 1))

def outcome (height count : Nat) (ma : Raw) (packed : Bool) : Option Ptr :=
  if height ≠ 1 then some 6025
  else if 74 < count then some 6011
  else if byte ma 78 = (if packed then 0 else 1) then none else some 6006

theorem policy (height count : Nat) (ma : Raw) (packed : Bool) :
    outcome height count ma packed = none ↔ Allowed height count ma packed := by
  by_cases d : height = 1
  · by_cases c : count ≤ 74
    · cases packed <;> simp [Allowed,outcome,d,c,Nat.not_lt.mpr c]
    · simp [Allowed,outcome,d,c,Nat.lt_of_not_ge c]
  · simp [Allowed,outcome,d]

theorem run (im : BytesAt s p ma.data) (width : ma.data.length = 1698)
    (depth count : Ptr) (packed : Bool) :
    access depth count p packed s = match outcome depth.toNat count.toNat ma packed with
      | some code => .err code s
      | none => .ok () s := by
  have read : s.readU8 (p+78) = byte ma 78 := AccountImage.asByte im 78 (by omega)
  by_cases d : depth.toNat = 1
  · have good : depth = 1 := UInt64.toNat_inj.mp d
    have gate : SolanaM.require (depth == 1) 6025 s = .ok () s := by rw [good];rfl
    rw [access,bind gate]
    by_cases c : count.toNat ≤ 74
    · have ok : SolanaM.require (decide (count ≤ 74)) 6011 s = .ok () s :=
        (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr c),rfl⟩
      have mode : loadU8 p 78 s = .ok (byte ma 78) s := by rw [← read];rfl
      rw [bind ok,bind mode]
      simp only [outcome,ite_eq_right (fun e => e d : ¬depth.toNat ≠ 1),
        ite_eq_right (Nat.not_lt.mpr c),SolanaM.require,beq_iff_eq]
      split <;> split <;> rfl
    · have no : ¬count ≤ 74 := fun ok => c (UInt64.le_iff_toNat_le.mp ok)
      rw [decide_eq_false no,outcome,ite_eq_right (fun e => e d : ¬depth.toNat ≠ 1),ite_eq_left (Nat.lt_of_not_ge c)]
      rfl
  · have no : depth ≠ 1 := fun eq => d (congrArg UInt64.toNat eq)
    rw [access,beq_eq_false_iff_ne.mpr no,outcome,ite_eq_left d]
    rfl

variable (wire : ValidSerializedInput s p xs len) (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (many : 10 ≤ xs.length) (fmt : PlaceShape.Format (BankWire.message s p xs len) packed)
    (fixed : headers p len xs s = .ok () t) (im : BytesAt t (margin p xs) ma.data)
    (width : ma.data.length = 1698)
include wire low many fmt fixed im width

theorem checked (depth : Ptr) :
    PlacementEntry.run p depth s =
      match outcome depth.toNat xs.length ma packed with
      | some code => .err code t
      | none => commit p len xs packed t := by
  rw [PlacementRoute.dispatch wire low many fmt,selected,bind fixed]
  have decision := run im width depth (UInt64.ofNat xs.length) packed
  rw [countEq wire] at decision
  cases h : outcome depth.toNat xs.length ma packed with
  | none => rw [h] at decision;exact bind decision _
  | some code => rw [h] at decision;exact refused decision _

theorem success {u : SvmState} :
    PlacementEntry.run p height s = .ok () u ↔
      Allowed height.toNat xs.length ma packed ∧ commit p len xs packed t = .ok () u := by
  rw [checked wire low many fmt fixed im width,← policy]
  cases outcome height.toNat xs.length ma packed <;> simp

theorem refusal {code : Ptr} (bad : outcome height.toNat xs.length ma packed = some code) :
    PlacementEntry.run p height s = .err code t := by
  rw [checked wire low many fmt fixed im width,bad]

end Program.PlacementAccess
