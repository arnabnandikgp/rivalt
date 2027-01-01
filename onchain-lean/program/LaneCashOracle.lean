import LaneCashWithdraw

namespace Program.LaneCashOracle
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts market)
open LaneCashPlan (snapshot)
open Governance (field Env)
open Portfolio (Row)
open CollectSelected (Accepted)
variable {risk : Ptr} {e : Env} {a : Accounts} {x : Row} {rows : List Raw} {ks : List Key}
    {st price : Raw} {keys : RiskWire.Keys}

def mid (a : Accounts) := UInt32.ofNat (decode (market a))
def names (keys : RiskWire.Keys) := [keys.state,keys.risk]

structure Derived (e : Env) (a : Accounts) (keys : RiskWire.Keys) : Prop where
  marketKey : ∃ b, e.derive [Creation.seed "market",market a] = some (keys.market,b)
  stateKey : ∃ b, e.derive [Creation.seed "mstate",market a] = some (keys.state,b)
  riskKey : ∃ b, e.derive [Creation.seed "risk_snap",field a.domain 10 2,market a] = some (keys.risk,b)

def row (a : Accounts) (price : Raw) : Row :=
  ⟨mid a,Venue.Release.leg a.position,RiskWire.signed price.data 135 16 * Portfolio.quantum,
    RiskWire.signed price.data 181 16,read price.data 177 2,read price.data 179 2⟩

theorem load (h : Derived e a keys) :
    snapshot e a rows = some (x,ks) ↔
      RiskWire.load e.runtime e.clock a.domain.account.key rows keys (mid a)
        (Venue.Release.leg a.position) = some x ∧ ks = names keys := by
  obtain ⟨⟨_,one⟩,⟨_,two⟩,⟨_,three⟩⟩ := h
  simp [snapshot,one,two,three,Option.bind_eq_some_iff,names,mid,RiskWire.load]
  grind

theorem host (h : Derived e a keys) (sel : RiskWire.lookup rows keys.state = some st)
    (find : RiskWire.lookup rows keys.risk = some price) :
    snapshot e a rows = some (x,ks) ↔
      CollectPath.Valid e st keys.market ∧ Accepted e a.domain.account.key keys.market st price (mid a) ∧
      byte price 242 ≤ 1 ∧ x = row a price ∧ ks = names keys := by
  rw [load h]
  simp [RiskWire.load,sel,find,Option.bind_eq_some_iff,guard,CollectPath.Valid,Accepted,
    CollectWindow.Current,row,and_assoc]
  grind

theorem ready (h : Derived e a keys) (ok : snapshot e a rows = some (x,ks)) :
    ∃ st price, RiskWire.lookup rows keys.state = some st ∧
      RiskWire.lookup rows keys.risk = some price ∧ CollectPath.Valid e st keys.market := by
  have load := ((load h).mp ok).1
  simp [RiskWire.load,Option.bind_eq_some_iff,guard] at load
  obtain ⟨st,one,risk,two,header,_,link,_⟩ := load
  exact ⟨st,risk,one,two,header,link.1⟩

theorem rates (a : Accounts) (price : Raw) :
    ActivateBounds.Valid price ↔ CollectRow.Rates (row a price) :=
  CollectRates.valid a.position price 0

end Program.LaneCashOracle
