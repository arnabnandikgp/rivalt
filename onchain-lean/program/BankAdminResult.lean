import BankAdminForm

namespace Program.BankAdminResult
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankAdminCount
variable {e : Governance.Env}

open BankAdminForm

/-! The four and six slot branches test the header before authority.
The five slot branch runs the authority and market checks first. -/
structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) : Prop where
  wire : ValidSerializedInput s p xs len
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  role : xs.length = 4 → 16 ≤ len →
    (message s p xs len).take 8 = [36,223,162,98,168,209,75,151] →
    BankAccess.Role s p xs len e
  market : xs.length = 5 → BankGate.Market s p xs len e
  risk : xs.length = 6 → 18 ≤ len →
    (message s p xs len).take 8 = [82,251,31,123,11,149,198,159] →
    BankRisk.Risk s p xs len e

variable (h : Input s p xs len e)
include h

theorem selected (ok : Govern.entry p s = .ok () t) :
    Framed xs.length len (message s p xs len) := by
  have im := (BankLayout.instruction h.wire h.below).2.1
  have size : (message s p xs len).length = len.toNat := length ..
  by_cases a : xs.length = 4
  · by_cases form : roleForm s p xs len
    · obtain ⟨sz,tag⟩ := form
      exact .inl ⟨a,sz,(AccountImage.tagEq im (by rw [size];have : 16 ≤ len.toNat := UInt64.le_iff_toNat_le.mp sz;omega) 0x974bd1a862a2df24).mp tag⟩
    rw [badRole h.wire a form] at ok
    contradiction
  by_cases b : xs.length = 5
  · exact BankAdminForm.five (h.market b) b ok
  by_cases c : xs.length = 6
  · by_cases form : revisionForm s p xs len
    · obtain ⟨sz,tag⟩ := form
      right; right; right
      exact ⟨c,sz,(AccountImage.tagEq im (by rw [size];have : 18 ≤ len.toNat := UInt64.le_iff_toNat_le.mp sz;omega) 0x9fc6950b7b1ffb52).mp tag⟩
    rw [badRevision h.wire c form] at ok
    contradiction
  rw [other h.wire a b c] at ok
  contradiction

theorem complete : BankGovern.Result s p xs len e (Govern.entry p s) := by
  by_cases frame : Framed xs.length len (message s p xs len)
  · rcases frame with ⟨a,wide,tag⟩ | ⟨b,wide,tag⟩ | ⟨b,wide,tag⟩ | ⟨c,wide,tag⟩
    · exact BankGovernRole.role (h.role a wide tag)
    · exact BankGovernMarket.status (h.market b) wide b tag
    · exact BankGovernMarket.configure (h.market b) wide b tag
    · exact BankGovernRisk.maintenance (h.risk c wide tag)
  cases step : Govern.entry p s with
  | ok v t =>
    cases v
    exact (frame (selected h step)).elim
  | err =>
    refine ⟨?_,rfl⟩
    cases eq : Governance.dispatch e (GovernArgs.arguments (message s p xs len)) (BankTable.records s p xs) with
    | none => rfl
    | some => exact (frame (host eq)).elim

theorem decision :
    GovernProof.Success (Govern.entry p s) ↔
      ∃ out, GovernContract.Contract e (GovernArgs.arguments (message s p xs len)) (BankTable.records s p xs) out :=
  BankGovern.accepted (complete h)

theorem refused {code : Ptr} (err : Govern.entry p s = .err code t) :
    Governance.dispatch e (GovernArgs.arguments (message s p xs len)) (BankTable.records s p xs) = none ∧
    OwnerEvents.traceOf t = OwnerEvents.traceOf s ∧ OwnerReceipt.visible s (Govern.entry p s) = s := by
  have agree := complete h
  rw [err] at agree
  exact ⟨agree.1,BankAdminTrace.refused h.wire err⟩

end Program.BankAdminResult
