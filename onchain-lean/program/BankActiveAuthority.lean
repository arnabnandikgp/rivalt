import BankCounterFrame

namespace Program.BankActiveAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}

/-! Bind all thirteen data records once. Derive views at later stack
depths using the actual successful prefix of the entry. -/
structure Accounts (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : Prop where
  bank : Bank s p xs len e keys
  receiver : BankWire.program s p xs len = e.runtime.clearing
  cfg : Data xs 1 42
  dom : Data xs 2 82
  market : Data xs 3 83
  insurance : Data xs 6 92
  fees : Data xs 7 69
  budget : Data xs 8 76
  layout : Data xs 9 64
  counter : ∀ i, 10 ≤ i → i < 14 → Data xs i 59

structure Services (s : SvmState) (x : ActivateAdmission.Slots) (e : Env)
    (r : ActivateAdmission.Rows) : Prop where
  cfg : Derives e r.p [[99,102,103]] (GovernLookup.protocolResult s x.p x.pid)
  dom : ∀ t, GovernLookup.protocolKey x.p x.pid s = .ok () t →
    Derives e r.d [[100,111,109,97,105,110],field r.d 10 2] (GovernLookup.domainResult t x.d x.pid)
  market : ∀ t, Govern.authority x.g x.p x.d x.pid s = .ok () t →
    Derives e r.m [[109,97,114,107,101,116],field r.m 42 4] (GovernLookup.marketResult t x.m x.pid)
  state : ∀ t u, Govern.authority x.g x.p x.d x.pid s = .ok () t → Create.marketRecord x.m x.pid t = .ok () u →
    Derives e r.st [[109,115,116,97,116,101],field r.m 42 4] (ObserveMarket.stateResult u x.m x.st x.pid)
  risk : ∀ t, ActivateAdmission.admin x s = .ok () t →
    Derives e r.a (GovernRisk.seeds r.d r.m) (GovernLookup.riskResult t x.d x.m x.a x.pid)

variable (h : Accounts s p xs len e keys)
include h

theorem pid (frame : Frame s t used) :
    Address.Stored t (OwnerPair.program p xs len) e.runtime.clearing := by
  rw [← h.receiver]
  exact keyAfter (BankLayout.instruction h.bank.table.wire h.bank.table.below).2.2 frame

theorem address (frame : Frame s t used) (idx : i < xs.length) :
    Address.Stored t (AccountView.keyPtr (accPtr p xs i)) (row s p xs i).account.key :=
  keyAfter (slot h.bank.table idx).info.address frame

theorem account (frame : Frame s t used) (valid : Data xs i n) :
    Image t (accPtr p xs i) (row s p xs i) :=
  after (BankTable.image h.bank.table valid) frame

variable (svc : Services s (ActivateRoute.slots p xs len) e (rows s p xs))
include svc

theorem root : ObserveAccess.Admin s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (accPtr p xs 3) (accPtr p xs 4) (OwnerPair.program p xs len) e
    (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4) := by
  have room := h.bank.room
  have core : Core s p xs len e :=
    ⟨h.bank.table,h.receiver,by omega,h.cfg,h.dom,svc.cfg,svc.dom⟩
  have link := BankAuthority.linked core
  refine ⟨link,?_⟩
  intro t ok
  have frame := (GovernRoot.authority link).frame t ok
  have lev := frame.level
  exact ⟨⟨account h frame h.market,pid h frame,BankTable.size.trans h.market.width,
    by omega,svc.market t ok⟩,address h frame h.dom.index,account h frame h.bank.state,
    BankTable.size.trans h.bank.state.width,by omega,fun u => svc.state t u ok⟩

theorem identity : ActivateAdmission.Identity s (ActivateRoute.slots p xs len) e (rows s p xs) := by
  have admin := root h svc
  refine ⟨admin,BankTable.image h.bank.table h.bank.state,?_⟩
  intro t ok
  have frame := (ObserveAccess.authorized admin 6004).frame t ok
  have lev := frame.level
  have room := h.bank.room
  exact ⟨account h frame h.bank.risk,account h frame h.market,address h frame h.dom.index,
    pid h frame,BankTable.size.trans h.bank.risk.width,BankTable.size.trans h.market.width,
    by omega,svc.risk t ok⟩

end Program.BankActiveAuthority
