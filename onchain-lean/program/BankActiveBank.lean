import BankActiveCounters

namespace Program.BankActiveBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankActiveAuthority

/-! All account images and intermediate frames now come from the
serialized bank. Each service agreement is conditional on reaching
its segment, and permits an unsuccessful address lookup. -/
structure Calls (s : SvmState) (x : ActivateAdmission.Slots) (e : Env)
    (r : ActivateAdmission.Rows) : Prop where
  admin : Services s x e r
  reserves : ∀ t, ActivateAdmission.authorize x s = .ok () t → BankActiveAssets.Lookups t x e r
  shards : ∀ t u, ActivateAdmission.authorize x s = .ok () t → ActivateAdmission.assets x t = .ok () u →
    BankActiveCounters.Lookups u x e r

variable (h : Accounts s p xs len e keys)
    (svc : Calls s (ActivateRoute.slots p xs len) e (rows s p xs))
include h svc

theorem admission : ActivateAdmission.View s (ActivateRoute.slots p xs len) e (rows s p xs) := by
  have admin := BankActiveAuthority.identity h svc.admin
  have assets (t : SvmState) (auth : ActivateAdmission.authorize (ActivateRoute.slots p xs len) s = .ok () t) :=
    BankActiveAssets.assets h ((ActivateAdmission.authorized admin).frame t auth) (svc.reserves t auth)
  refine ⟨admin,assets,?_⟩
  intro t u auth valid
  have frame := compose ((ActivateAdmission.authorized admin).frame t auth)
    ((ActivateAdmission.reserved (assets t auth)).frame u valid)
  exact BankActiveCounters.counters h frame (svc.shards t u auth valid)

theorem linked :
    ActivateInput.Linked s p xs len (ActivateRoute.slots p xs len) e (rows s p xs) (message s p xs len) :=
  BankActiveInput.link h.bank (admission h svc)

theorem decision : GovernProof.Success (Activate.entry p s) ↔
    BankActivate.Rule e (rows s p xs) (message s p xs len) :=
  BankActivate.decision (linked h svc)

theorem committed (ok : Activate.entry p s = .ok () t) :
    BankRetain.Preserved s t p xs len writes ∧ traceOf t = traceOf s ∧
      ActivateInput.Host e (message s p xs len) (rows s p xs) (row t p xs 4) (row t p xs 5) := by
  have link := linked h svc
  obtain ⟨kept,quiet,_⟩ := BankActivePost.committed h.bank.table link ok
  obtain ⟨_,_,host,out,n,seq,_,_,rfl,rfl⟩ := ActivateEntry.committed link ok
  have left : row t p xs 4 = ActivateWrite.state (rows s p xs).st n := by
    have size := (overwrite (rows s p xs).st.data (encode 8 n.toNat ++ [2]) 42
      (by simp [width,link.ss])).1
    exact congrArg (fun bs => {row s p xs 4 with data := bs})
      (atRow out.state (size.trans BankTable.size))
  have right : row t p xs 5 = ActivateWrite.risk (rows s p xs).a n seq := by
    have first := length64 (rows s p xs).a.data 169 n (by rw [link.sz];decide)
    have last := length64 _ 230 seq (by rw [first,link.sz];decide)
    exact congrArg (fun bs => {row s p xs 5 with data := bs})
      (atRow out.risk (last.trans (first.trans BankTable.size)))
  rw [left,right]
  exact ⟨kept,quiet,host⟩

end Program.BankActiveBank
