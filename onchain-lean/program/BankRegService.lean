import BankRegScratch

namespace Program.BankRegService
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance RegisterTree BankRegScratch GovernInput OwnerScratch CreateBank
variable {x : Slots} {plan : Plan} {e : Env} {a o y : Raw} {seeds : List Bytes} {used : Nat}

/- Runtime assumptions for the two six-seed directory allocations.
The parent gate, privileges, writable roles, checked amounts and all
readback obligations are derived by the caller. -/
structure Node (s : SvmState) (x : Slots) (plan : Plan) (e : Env)
    (o d y : Raw) (seeds : List Bytes) : Prop where
  derives : ∀ t, plan.check s = .ok () t →
    e.derive seeds = RegisterNode.result (plan.buf t)
      (RegisterNode.lookup (plan.args t) (plan.buf t) x.pid)
  bank : ∀ t, plan.check s = .ok () t → CreateFresh.Ready o d y 0 →
    ∀ u, RegisterNode.lookup (plan.args t) (plan.buf t) x.pid = .ok 0 u →
    RegisterNode.prepare x.dst x.pid (plan.buf t) (plan.args t) = .ok () (RegisterNode.signer u (plan.buf t)) →
    Bank (RegisterNode.signer u (plan.buf t)) x.g x.dst x.sys x.pid 34
      (plan.buf t+16) o.account.key e.runtime.clearing (funds s x.g)
  frame : ∀ t b w, plan.check s = .ok () t → Open t w x plan b →
    BankSetupMap.Call t w x.g x.dst 34 ∧ w.readU8 (plan.buf t+160) = b

structure Page (s : SvmState) (x : Slots) (e : Env) (o d y : Raw) (seeds : List Bytes) : Prop where
  derives : ∀ t, RegisterPageRoute.auth x s = .ok () t →
    e.derive seeds = CreateFind.result (RegisterPageRoute.buf t)
      (CreateSingle.search (RegisterPageRoute.args x t) (RegisterPageRoute.buf t) 5 x.pid)
  bank : ∀ t, RegisterPageRoute.auth x s = .ok () t → CreateFresh.Ready o d y 0 →
    ∀ b, e.derive seeds = some (d.account.key,b) →
    ∀ u, CreateSingle.search (RegisterPageRoute.args x t) (RegisterPageRoute.buf t) 5 x.pid = .ok 0 u →
    Bank (CreateFind.finish u (RegisterPageRoute.buf t) 5) x.g x.dst x.sys x.pid 4393
      (RegisterPageRoute.buf t) o.account.key e.runtime.clearing (funds s x.g)
  frame : ∀ t b w, RegisterPageRoute.auth x s = .ok () t → RegisterPageRoute.opened s t w x b →
    BankSetupMap.Call t w x.g x.dst 4393 ∧ w.stackSp.toNat + 424 = t.stackSp.toNat

theorem view (input : CreateFresh.Linked s x.g x.dst x.sys o a y 0)
    (svc : Node s x plan e o a y seeds)
    (area : ∀ t, plan.check s = .ok () t →
      Frame s t used ∧ t.rent = s.rent ∧ Area t (plan.args t) (plan.buf t)) :
    View s x plan e o a y seeds := by
  refine ⟨input,?_⟩
  intro t ok
  obtain ⟨fr,rent,scratch⟩ := area t ok
  refine ⟨svc.derives t ok,?_,?_,svc.bank t ok,fun b w op => (svc.frame t b w ok op).2⟩
  · intro u found
    have key := keyAfter input.dest.address fr
    exact (keepInput key.bytes key.above (preserved scratch found).1).data
  · intro u found
    exact (preserved scratch found).2.trans rent

theorem page (input : CreateFresh.Linked s x.g x.dst x.sys o a y 0)
    (svc : Page s x e o a y seeds) (yes : RegisterPageRoute.auth x s = .ok () t)
    (fr : Frame s t 168) (room : 160 ≤ t.stackSp.toNat) :
    CreateSingle.Mapping s (RegisterPageRoute.args x t) x.g x.dst x.sys x.pid
      (RegisterPageRoute.buf t) 5 4393 e o a y seeds := by
  have scratch := pageArea room x
  have top := BankSetupSearch.level room
  refine ⟨input,by rw [show RegisterPageRoute.buf t = BankSetupSearch.base t from rfl,top]
                   exact Nat.le_of_lt t.stackSp.toNat_lt,
    by decide,svc.derives t yes,?_,?_,svc.bank t yes⟩
  · intro u found
    have key := keyAfter input.dest.address fr
    exact (keepInput key.bytes key.above (BankSetupSearch.preserved scratch found).1).data
  · intro u found
    exact (BankSetupSearch.preserved scratch found).2.trans (directoryRent yes)

end Program.BankRegService
