import BankActiveAuthority

namespace Program.BankActiveAssets
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankActiveAuthority

structure Lookups (s : SvmState) (x : ActivateAdmission.Slots) (e : Env)
    (r : ActivateAdmission.Rows) : Prop where
  insurance : Derives e r.ins [Creation.seed "ins",field r.m 42 4]
    (ActivateInsurance.insResult s x.m x.ins x.pid)
  fees : ∀ t, ActivateAdmission.insurance x s = .ok () t →
    Derives e r.fees (ActivateLaneKey.seeds r.m false) (ActivateLaneKey.result t x.m x.fees x.pid false)
  budget : ∀ t u, ActivateAdmission.insurance x s = .ok () t → ActivateAdmission.fees x t = .ok () u →
    Derives e r.budget (ActivateLaneKey.seeds r.m true) (ActivateLaneKey.result u x.m x.budget x.pid true)
  layout : ∀ t u v, ActivateAdmission.insurance x s = .ok () t → ActivateAdmission.fees x t = .ok () u →
    ActivateAdmission.budget x u = .ok () v →
    Derives e r.layout [Creation.seed "risk_layout",field r.layout 42 4]
      (RegisterLookup.layoutResult v x.layout x.pid)

theorem assets (h : Accounts s p xs len e keys) (frame : Frame s t 448)
    (svc : Lookups t (ActivateRoute.slots p xs len) e (rows s p xs)) :
    ActivateAdmission.Assets t (ActivateRoute.slots p xs len) e (rows s p xs) := by
  let x := ActivateRoute.slots p xs len
  let r := rows s p xs
  have room := h.bank.room
  have lev := frame.level
  have ins : ActivateInsurance.View t x.m x.ins x.pid e r.m r.ins :=
    ⟨account h frame h.insurance,pid h frame,address h frame h.market.index,
      BankTable.size.trans h.insurance.width,by omega,svc.insurance⟩
  have fees (u : SvmState) (op : ActivateAdmission.insurance x t = .ok () u) :
      ActivateLaneKey.View u x.m x.fees x.pid e r.m r.fees false := by
    have f := compose frame ((ActivateInsurance.checked ins).frame u op)
    have level := f.level
    exact ⟨account h f h.fees,pid h f,address h f h.market.index,
      BankTable.size.trans h.fees.width,by omega,svc.fees u op⟩
  have paid (u v : SvmState) (i : ActivateAdmission.insurance x t = .ok () u)
      (j : ActivateAdmission.fees x u = .ok () v) : Frame s v 648 :=
    compose (compose frame ((ActivateInsurance.checked ins).frame u i))
      ((ActivateLane.checked (fees u i)).frame v j)
  have budget (u v : SvmState) (i : ActivateAdmission.insurance x t = .ok () u)
      (j : ActivateAdmission.fees x u = .ok () v) :
      ActivateLaneKey.View v x.m x.budget x.pid e r.m r.budget true := by
    have f := paid u v i j
    have level := f.level
    exact ⟨account h f h.budget,pid h f,address h f h.market.index,
      BankTable.size.trans h.budget.width,by omega,svc.budget u v i j⟩
  refine ⟨ins,fees,budget,?_⟩
  intro u v w i j k
  have f := compose (paid u v i j) ((ActivateLane.checked (budget u v i j)).frame w k)
  have level := f.level
  exact ⟨⟨account h f h.layout,pid h f,BankTable.size.trans h.layout.width,by omega,
    svc.layout u v w i j k⟩,address h f h.dom.index,account h f h.market,BankTable.size.trans h.market.width⟩

end Program.BankActiveAssets
