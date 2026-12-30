import LaneStartWire

namespace Program.LaneStartHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire
open LaneStartWire
open LaneStartRule (allocate)
open FirmWriteRule (Runtime)
open ProducerRegistration (rent allocated)

/-- Original account markers are checked before reading headers.
The producer and publication slots are consumed after the two creations. -/
def early (a : List Raw) : Bool :=
  let ks := a.map (·.account.key)
  decide (ks.take 9).Nodup && match ks[13]? with
    | some k => !(ks.take 13).contains k
    | none => false

def first (rt : Runtime) (msg : Bytes) (a : List Raw) (funds : List Nat) : Option UInt8 := do
  let gov::o::cfg::r::m::k::b::pos::_::_::_::_::_::sys::_ := a | none
  let _::_::_::_::_::_::_::0::_ := funds | none
  guard (msg.take 8 == selector && early a && headers rt.env gov o cfg r m k b sys && MakerInitRule.fresh pos)
  let (dst,bump) ← rt.find (positionSeeds m k)
  guard (dst == pos.account.key)
  return bump

def both (rt : Runtime) (msg : Bytes) (a : List Raw) (funds : List Nat) : Option (UInt8 × UInt8) := do
  let pb ← first rt msg a funds
  let _::_::_::r::_::k::_::_::lane::_ := a | none
  let _::balance::_::_::_::_::_::_::0::_ := funds | none
  guard (rent rt 157 ≤ balance && MakerInitRule.fresh lane)
  let (dst,lb) ← rt.find (laneSeeds r k)
  guard (dst == lane.account.key)
  return (pb,lb)

def calls (rt : Runtime) (msg : Bytes) (a : List Raw) (funds : List Nat) : List (Nat × Nat) :=
  if (both rt msg a funds).isSome then [(7,157),(8,191)]
  else if (first rt msg a funds).isSome then [(7,157)] else []

def cost (rt : Runtime) := rent rt 157 + rent rt 191

structure Receipt where
  rows : List Raw
  balances : List Nat
  events : List Bytes
  remainder : Nat

def attempt (rt : Runtime) (find : Find) (msg : Bytes) (a : List Raw) (funds : List Nat) :
    Option Receipt := do
  let [gov,o,cfg,r,m,k,b,pos,lane,producer,code,book,price,sys] := a | none
  let [g,balance,c,h,f,i,j,0,0,p,z,d,t,s] := funds | none
  let (pb,lb) ← both rt msg a funds
  guard (cost rt ≤ balance && decide (a.map (·.account.key)).Nodup &&
    identities rt.env gov o cfg r m k b producer code && 24 ≤ msg.length &&
    (ProducerRule.check producer code (key r 174)).isNone && publications find r k pos book price)
  let y ← allocate (capital m b) (terms msg) (read m.data (154+96*read m.data 150 4) 8)
    (read m.data 80 2) 0 0 ⟨0,0,0,0⟩
  let ip := allocated rt pos (positionData m k pb y.money.lane)
  let cap := allocated rt lane (laneData r k pos book price lb y.baseLimit)
  return ⟨[gov,o,cfg,r,LaneEndWire.writeMargin m y,k,LaneEndWire.writeBudget b y,
    ip,cap,producer,code,book,price,sys],
    [g,balance-cost rt,c,h,f,i,j,rent rt 157,rent rt 191,p,z,d,t,s],
    logs rt.env.slot m b ip cap y,balance-cost rt⟩

def commit (rt : Runtime) (candidate : Option Receipt) := do
  let x ← candidate
  if x.remainder == 0 || rent rt 0 ≤ x.remainder then some x else none

def attempted (candidate : Option Receipt) : List Bytes := (candidate.map Receipt.events).getD []

theorem accepted {rt : Runtime} {candidate : Option Receipt} {x : Receipt} :
    commit rt candidate = some x ↔ candidate = some x ∧
    (x.remainder = 0 ∨ rent rt 0 ≤ x.remainder) := by
  cases candidate <;> simp [commit]
  grind

theorem rollback {rt : Runtime} {x : Receipt} (low : 0 < x.remainder)
    (below : x.remainder < rent rt 0) : commit rt (some x) = none ∧
      attempted (some x) = x.events ∧ attempted (commit rt (some x)) = [] := by
  have no : commit rt (some x) = none := by
    simp [commit,show x.remainder ≠ 0 by omega,show ¬rent rt 0 ≤ x.remainder by omega]
  exact ⟨no,rfl,by rw [no]; rfl⟩

end Program.LaneStartHost
