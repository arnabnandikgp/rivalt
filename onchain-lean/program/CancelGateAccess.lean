import CancelGateInput

namespace Program.CancelGateAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open CancelGate (access)
open CollectSequence (bind)
variable {ma : Raw}
def Allowed (depth size : Nat) (ma : Raw) (packed : Bool) :=
  depth = 1 ∧ size ≤ 71 ∧ (packed = true → byte ma 78 = 0)

/-- Check total count after the minimum of seven has been established.
These error priorities cover height, capacity and mode only. -/
def outcome (height count : Nat) (ma : Raw) (packed : Bool) : Option Ptr :=
  if height ≠ 1 then some 6025
  else if 71 < count then some 6011
  else if packed = true → byte ma 78 = 0 then none else some 6006

theorem policy (height count : Nat) (ma : Raw) (packed : Bool) :
    outcome height count ma packed = none ↔ Allowed height count ma packed := by
  by_cases d : height = 1
  · by_cases c : count ≤ 71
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
    by_cases c : count.toNat ≤ 71
    · have ok : SolanaM.require (decide (count ≤ 71)) 6011 s = .ok () s :=
        (require_ok_iff ..).mpr ⟨decide_eq_true (UInt64.le_iff_toNat_le.mpr c),rfl⟩
      have mode : loadU8 p 78 s = .ok (byte ma 78) s := by rw [← read];rfl
      rw [bind ok,bind mode]
      cases packed
      · simp [outcome,d,Nat.not_lt.mpr c,SolanaM.require];rfl
      · by_cases isolated : byte ma 78 = 0
        · simp [outcome,d,Nat.not_lt.mpr c,isolated,SolanaM.require];rfl
        · simp [outcome,d,Nat.not_lt.mpr c,isolated,SolanaM.require];rfl
    · have no : ¬count ≤ 71 := fun ok => c (UInt64.le_iff_toNat_le.mp ok)
      rw [decide_eq_false no,outcome,ite_eq_right (fun e => e d : ¬depth.toNat ≠ 1),ite_eq_left (Nat.lt_of_not_ge c)]
      rfl
  · have no : depth ≠ 1 := fun eq => d (congrArg UInt64.toNat eq)
    rw [access,beq_eq_false_iff_ne.mpr no,outcome,ite_eq_left d]
    rfl

theorem checked (im : BytesAt s p ma.data) (width : ma.data.length = 1698)
    (height count : Ptr) (packed : Bool) :
    access height count p packed s = .ok () t ↔
      Allowed height.toNat count.toNat ma packed ∧ t = s := by
  rw [run im width,← policy]
  cases outcome height.toNat count.toNat ma packed <;> simp [eq_comm]

end Program.CancelGateAccess
