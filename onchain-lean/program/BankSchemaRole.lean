import BankSchemaMarket

namespace Program.BankSchemaRole
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open Governance GovernInput
variable {e : Governance.Env} {g c d m u a : Raw} {ix : Bytes}
    {gov cfg dom pid mp sp rp code : Ptr}
open BankSchema

structure Known (e : Env) (d a : Raw) : Prop where
  role : Identified e a (GovernAccess.seeds d a) 0x9afdf9e918c5db2e
  domain : CashWire.key a 10 = d.account.key
  writable : a.account.writable = true

def expected (c d a : Raw) : Ptr :=
  if byte c 8 = 7 ∧ byte d 8 = 7 ∧ byte a 8 = 7 then 6001 else 6004

variable (h : GovernAccess.Linked s p xs len e g c d a ix)
include h

theorem propagate (failure : Error (GovernAccess.admit p xs len s) code) :
    Error (Govern.entry p s) code := by
  obtain ⟨v,err⟩ := failure
  rw [GovernAccess.route h,err]
  exact ⟨v,rfl⟩

theorem role (ok : root p xs len s = .ok () t)
    (known : Known e d a) (old : byte a 8 ≠ 7) :
    Error (Govern.entry p s) 6004 := by
  have f := (GovernRoot.authority h.authority).frame _ ok
  have bad := BankSchema.bad (width := 88) (after h.account f) (keyAfter h.authority.id f) h.size
    (by rw [h.size];decide) known.role old 6004
  apply propagate h
  unfold GovernAccess.admit
  apply BankSchema.later ok
  rw [GovernAccess.check,GovernAccess.parts]
  exact ⟨t,by simp only [GovernMarket.head,Bind.bind,SolanaM.bind,bad]⟩

theorem report (base : Base e g c d) (known : Known e d a)
    (err : Govern.entry p s = .err code t) : code = expected c d a := by
  by_cases valid : byte c 8 = 7 ∧ byte d 8 = 7
  case neg =>
    have no : ¬ GovernContract.Root e g c d := by
      rintro ⟨_,cfg,_,dom⟩
      exact valid ⟨cfg.2.2.2.2.1,dom.2.2.2.2.1⟩
    rw [expected,ite_eq_right (fun yes => valid ⟨yes.1,yes.2.1⟩)]
    apply BankSchemaMarket.unique err
    apply propagate h
    unfold GovernAccess.admit
    apply BankSchema.before
    exact BankSchemaBase.denied h.authority base no
  have auth := BankSchemaBase.accepted h.authority base valid.1 valid.2
  by_cases active : byte a 8 = 7
  · have good : GovernAccess.Active e d a :=
      ⟨BankSchema.record (width := 88) h.account h.size known.role active,known.domain,known.writable⟩
    have receipt := GovernRenew.receipt h
    rw [err] at receipt
    rw [expected,ite_eq_left ⟨valid.1,valid.2,active⟩]
    exact (receipt.2.2 ⟨auth,good⟩).2
  obtain ⟨v,ok⟩ := (GovernRoot.authority h.authority).iff.mpr auth
  rw [expected,ite_eq_right (fun yes => active yes.2.2)]
  exact BankSchemaMarket.unique err (role h ok known active)

end Program.BankSchemaRole
