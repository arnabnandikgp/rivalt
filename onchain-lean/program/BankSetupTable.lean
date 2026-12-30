import BankSetupGuard
import BankActiveFront

namespace Program.BankSetupTable
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}

/- The same five leading records authorize both creation paths. Extract their
shape before requiring any address-service correspondence. -/
def Prefix (xs : List SerializedAccSpec) (id : Pubkey) :=
  BankParents.Parents xs id ∧ BankBody.Markets xs id

abbrev authorize (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) :=
  ObserveAccess.authorize (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (accPtr p xs 3) (accPtr p xs 4) (OwnerPair.program p xs len) code

theorem checked (h : BankObserved.Input s p xs len) (many : 5 ≤ xs.length)
    (room : 336 ≤ s.stackSp.toNat) (ok : authorize p xs len code s = .ok () t) :
    Prefix xs (receiver s p xs len) ∧ Frame s t 336 := by
  simp only [authorize,ObserveAccess.authorize,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,gov,mk⟩ := ok
  obtain ⟨parents,f⟩ := BankParents.authority h (by omega) gov
  obtain ⟨mc,⟨_,g,sc⟩,step⟩ := BankActiveFront.market (by have := f.level;omega) mk
  exact ⟨⟨parents,BankDescriptor.passed h (by omega) f mc,
    BankDescriptor.passed h (by omega) (compose f g) sc⟩,compose f step⟩

structure Lookups (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  cfg : Derives e (row s p xs 1) [[99,102,103]]
    (GovernLookup.protocolResult s (accPtr p xs 1) (OwnerPair.program p xs len))
  dom : ∀ t, GovernLookup.protocolKey (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t →
    Derives e (row s p xs 2) [[100,111,109,97,105,110],field (row s p xs 2) 10 2]
      (GovernLookup.domainResult t (accPtr p xs 2) (OwnerPair.program p xs len))
  market : ∀ t, GovernRoute.root p xs len s = .ok () t →
    Derives e (row s p xs 3) [[109,97,114,107,101,116],field (row s p xs 3) 42 4]
      (GovernLookup.marketResult t (accPtr p xs 3) (OwnerPair.program p xs len))
  state : ∀ t u, GovernRoute.root p xs len s = .ok () t →
    Create.marketRecord (accPtr p xs 3) (OwnerPair.program p xs len) t = .ok () u →
    Derives e (row s p xs 4) [[109,115,116,97,116,101],field (row s p xs 3) 42 4]
      (ObserveMarket.stateResult u (accPtr p xs 3) (accPtr p xs 4) (OwnerPair.program p xs len))

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  table : Table s p xs len
  id : BankWire.program s p xs len = e.runtime.clearing
  room : 496 ≤ s.stackSp.toNat
  passive : ∀ i, i < xs.length → (descriptor xs i).owner = receiver s p xs len →
    (descriptor xs i).isExecutable = 0
  service : Lookups s p xs len e

theorem admin (h : Context s p xs len e) (many : 5 ≤ xs.length)
    (pre : Prefix xs (receiver s p xs len)) :
    ObserveAccess.Admin s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (accPtr p xs 3) (accPtr p xs 4) (OwnerPair.program p xs len) e
      (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) (row s p xs 4) := by
  have data {j n : Nat} (idx : j < xs.length) (v : Field xs j n (receiver s p xs len)) :
      Data xs j n := ⟨idx,v.width,h.passive _ idx v.owner⟩
  have room := h.room
  have core : Core s p xs len e :=
    ⟨h.table,h.id,by omega,data (by omega) pre.1.config,data (by omega) pre.1.domain,
      h.service.cfg,h.service.dom⟩
  have link := BankAuthority.linked core
  refine ⟨link,?_⟩
  intro t ok
  have f := (GovernRoot.authority link).frame t ok
  have lev := f.level
  have pid := (BankLayout.instruction h.table.wire h.table.below).2.2
  rw [h.id] at pid
  have m := data (by omega) pre.2.market
  have st := data (by omega) pre.2.state
  exact ⟨⟨after (BankTable.image h.table m) f,keyAfter pid f,BankTable.size.trans m.width,
    by omega,h.service.market t ok⟩,keyAfter (slot h.table core.dom.index).info.address f,
    after (BankTable.image h.table st) f,BankTable.size.trans st.width,by omega,
    fun u => h.service.state t u ok⟩

end Program.BankSetupTable
