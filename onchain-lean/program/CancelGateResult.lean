import CancelGateRaw
import CancelGateAccess

namespace Program.CancelGateResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open BankObserved
open CancelGateInput (slots rows headers run)

open CancelGateRaw (Required)
open CancelGateAccess (Allowed)
open CollectSequence (bind)
open MakerRoute (countEq)

def Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len height : Ptr)
    (e : Env) (packed : Bool) :=
  Required s p xs len ∧ CancelGateCheck.Rule e (rows s p xs) ∧
    Allowed height.toNat xs.length (rows s p xs).ma packed

theorem parts (p len height : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :
    run p len height xs packed = (do
      SolanaM.require (UInt64.ofNat xs.length >= 7) Err.notEnoughAccountKeys
      headers p len xs
      CancelGate.access height (UInt64.ofNat xs.length) (dataPtr (accPtr p xs 4)) packed :
        SolanaM Unit) := rfl

theorem few (wire : ValidSerializedInput s p xs len) (small : xs.length < 7)
    (height : Ptr) (packed : Bool) :
    run p len height xs packed s = .err Err.notEnoughAccountKeys s := by
  have no : ¬ (UInt64.ofNat xs.length ≥ 7) := by
    rw [ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact Nat.not_le.mpr small
  rw [parts,decide_eq_false no]
  rfl

theorem enough (wire : ValidSerializedInput s p xs len) (many : 7 ≤ xs.length)
    (height : Ptr) (packed : Bool) :
    run p len height xs packed s =
      (headers p len xs >>= fun _ =>
        CancelGate.access height (UInt64.ofNat xs.length) (dataPtr (accPtr p xs 4)) packed) s := by
  have yes : SolanaM.require (decide (UInt64.ofNat xs.length ≥ 7))
      Err.notEnoughAccountKeys s = .ok () s := by
    rw [require_ok_iff,decide_eq_true_eq,ge_iff_le,UInt64.le_iff_toNat_le,countEq wire]
    exact ⟨many,rfl⟩
  rw [parts,bind yes]

variable (h : CancelGateRaw.Runtime s p xs len e)
include h

theorem checked (height : Ptr) (packed : Bool) :
    Spec s (run p len height xs packed s) 464 (Ready s p xs len height e packed) := by
  by_cases many : 7 ≤ xs.length
  · rw [enough h.bank.wire many]
    have fixed := CancelGateRaw.fixed h many
    have step (u : SvmState) (ok : headers p len xs s = .ok () u) (fr : Frame s u 464) :
        Spec u (CancelGate.access height (UInt64.ofNat xs.length) (dataPtr (accPtr p xs 4)) packed u)
          0 (Allowed height.toNat xs.length (rows s p xs).ma packed) := by
      have req := (fixed.iff.mp ⟨_,ok⟩).1
      have im := CancelGateInput.images (CancelGateRaw.input h req)
      apply asSpec
      intro v
      have result := CancelGateAccess.checked (t:=v) (after im.ma fr).bytes im.maSize
        height (UInt64.ofNat xs.length) packed
      rw [countEq h.bank.wire] at result
      exact result
    exact GovernCheck.change (combine fixed step) and_assoc
  · rw [few h.bank.wire (Nat.lt_of_not_ge many)]
    constructor
    · simp [GovernProof.Success,Ready,Required,many]
    · intro t impossible
      cases impossible

end Program.CancelGateResult
