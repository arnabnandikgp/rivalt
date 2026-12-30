import BankObservation

namespace Program.BankObservationReader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObservation

structure Services (s : SvmState) (x : Slots) (e : Env) (d m st a : Raw) : Prop where
  domain : Derives e d [[100,111,109,97,105,110],field d 10 2] (GovernLookup.domainResult (start s) x.d x.pid)
  market : ∀ t, Create.domainRecord x.d x.pid (start s) = .ok () t →
    Derives e m [[109,97,114,107,101,116],field m 42 4] (GovernLookup.marketResult t x.m x.pid)
  state : ∀ t u, Create.domainRecord x.d x.pid (start s) = .ok () t →
    Create.marketRecord x.m x.pid t = .ok () u →
    Derives e st [[109,115,116,97,116,101],field m 42 4] (ObserveMarket.stateResult u x.m x.st x.pid)
  risk : ∀ t u, Create.domainRecord x.d x.pid (start s) = .ok () t →
    Observe.market x.d x.m x.st x.pid 6004 t = .ok () u →
    Derives e a (GovernRisk.seeds d m) (GovernLookup.riskResult u x.d x.m x.a x.pid)

def Reader (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  Services s (slots p xs 4 len) e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3)

variable (h : Common s p xs len e) (svc : Reader s p xs len e)
include h svc

theorem read :
    ObserveAccess.Reader (start s) (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (OwnerPair.program p xs len) e (row s p xs 0) (row s p xs 1) (row s p xs 2) (row s p xs 3) := by
  let x := slots p xs 4 len
  have first := beginFrame h
  have space := h.room
  have level := first.level
  have dom : CreateMargin.View (start s) x.d x.pid e (row s p xs 0) :=
    ⟨account h first h.domain,BankTable.size.trans h.domain.width,pid h first,by omega,svc.domain⟩
  have market (t : SvmState) (step : Create.domainRecord x.d x.pid (start s) = .ok () t) :
      ObserveMarket.View t x.d x.m x.st x.pid e (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
    have f : Frame s t 128 := compose first ((CreateMargin.checked dom).frame t step)
    have dep := f.level
    exact ⟨⟨account h f h.market,pid h f,BankTable.size.trans h.market.width,by omega,svc.market t step⟩,
      address h f h.domain.index,account h f h.state,BankTable.size.trans h.state.width,
      by omega,fun u => svc.state t u step⟩
  refine ⟨dom,market,?_⟩
  intro t u ok valid
  have f : Frame s u 304 := compose (compose first ((CreateMargin.checked dom).frame t ok))
    ((ObserveMarket.checked (market t ok) 6004).frame u valid)
  have dep := f.level
  exact ⟨account h f h.risk,account h f h.market,address h f h.domain.index,pid h f,
    BankTable.size.trans h.risk.width,BankTable.size.trans h.market.width,by omega,svc.risk t u ok valid⟩

theorem beforeFeed (i : Nat) (profile : UInt8)
    (ok : auth (slots p xs i len) profile (start s) = .ok () t) : Frame s t 416 :=
  compose (beginFrame h) ((ObserveAccess.readable (read h svc) profile).frame t ok)

end Program.BankObservationReader
