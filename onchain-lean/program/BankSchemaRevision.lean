import BankSchemaRisk

namespace Program.BankSchemaRevision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

open BankSchemaGate BankSchemaRisk

def expected (c d m u a : Raw) (ix : Bytes) : Ptr := by
  letI : Decidable (Ready m a) := by unfold Ready;infer_instance
  letI : Decidable (GovernWords.Allowed m u a ix) := by unfold GovernWords.Allowed;dsimp only;infer_instance
  exact (prefixCode c d m u 6007).getD
    (if byte u 50 ≠ 2 then 6007 else
     if Ready m a then if GovernWords.Allowed m u a ix then 6010 else 6007 else 6004)

theorem split (p len : Ptr) (xs : List SerializedAccSpec) :
    GovernRisk.admit p xs len =
      (start p xs len >>= fun _ => GovernRisk.inspectRisk p xs len) := by
  rw [start,GovernRole.assoc]
  rfl

variable (h : GovernRisk.Linked s p xs len e g c d m u a ix)
include h

theorem propagate (bad : Error (GovernRisk.admit p xs len s) code) :
    Error (Govern.entry p s) code := by
  obtain ⟨v,err⟩ := bad
  rw [GovernRisk.route h,err]
  exact ⟨v,rfl⟩

theorem wrong (known : Known e d m a) (admit : GovernGate.admitted s p xs len t)
    (active : byte u 50 = 2) (no : ¬ Ready m a) : Error (Govern.entry p s) 6004 := by
  have pass := GovernRisk.live h admit
  rw [ite_eq_left active] at pass
  have bad := BankSchemaRisk.inspect h known admit no
  obtain ⟨v,auth,terms⟩ := admit
  apply propagate h
  rw [GovernRisk.admit]
  apply BankSchema.later auth
  apply BankSchema.later terms
  rw [GovernRisk.inspectRisk,GovernRisk.parts]
  exact ⟨t,by simp only [Bind.bind,SolanaM.bind,pass,bad]⟩

theorem report (base : Base e g c d) (pair : Pair e d m u) (known : Known e d m a)
    (err : Govern.entry p s = .err code t) : code = expected c d m u a ix := by
  have gate := BankSchemaGate.check h.shared base pair
  rw [h.count,ite_eq_left rfl] at gate
  unfold expected
  cases result : prefixCode c d m u 6007 with
  | some n =>
    rw [result] at gate
    apply BankSchemaMarket.unique err
    apply propagate h
    rw [split]
    apply BankSchema.before
    exact gate
  | none =>
    rw [result] at gate
    obtain ⟨v,pre⟩ := (GovernGate.ready h.shared).mpr gate
    by_cases active : byte u 50 = 2
    case neg =>
      rw [ite_eq_left active]
      exact BankSchemaMarket.unique err (propagate h ⟨v,GovernRisk.inactive h pre active⟩)
    rw [ite_eq_right (fun inactive => inactive active)]
    by_cases yes : Ready m a
    · rw [ite_eq_left yes]
      have receipt := GovernCommit.receipt h
      rw [err] at receipt
      have auth : GovernRisk.Authorized e g c d m u a :=
        ⟨gate.1,gate.2,snapshot h known yes⟩
      obtain ⟨_,allow,deny⟩ := receipt.2.2 auth
      by_cases valid : GovernWords.Allowed m u a ix
      · rw [ite_eq_left valid]
        exact allow valid
      rw [ite_eq_right valid]
      exact deny valid
    rw [ite_eq_right yes]
    exact BankSchemaMarket.unique err (wrong h known pre active yes)

end Program.BankSchemaRevision
