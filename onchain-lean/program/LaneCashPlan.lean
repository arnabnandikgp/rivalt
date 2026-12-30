import LaneCashPrior

namespace Program.LaneCashPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open Governance (Env field)
open Creation (seed zeros)
open LaneCashBacking (Allocation)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)

def snapshot (e : Env) (a : Accounts) (xs : List Raw) : Option (Row × List Key) := do
  let id := market a
  let (marketKey,_) ← e.derive [seed "market",id]
  let (state,_) ← e.derive [seed "mstate",id]
  let (risk,_) ← e.derive [seed "risk_snap",field a.domain 10 2,id]
  -- Snapshot loading consumes only the state and risk keys.
  let x ← RiskWire.load e.runtime e.clock a.domain.account.key xs
      ⟨marketKey,state,risk,0⟩ (UInt32.ofNat (decode id)) (leg a.position)
  return (x,[state,risk])

structure AccountsPaid where
  ledger : Raw
  pool : Raw
  allocation : Allocation

def funds (l p : Raw) : Allocation :=
  ⟨LaneEndLedger.ledger l,read p.data 48 16,read p.data 64 16,read p.data 80 8⟩

def load (e : Env) (a : Accounts) (xs : List Raw) : Option (Raw × Raw) := do
  let (ledger,_) ← e.derive (LaneEndWitness.ledgerSeeds a.domain)
  let l ← RiskWire.lookup xs ledger
  guard (l.account.writable && RiskWire.schema e.runtime l 76 LaneEndWire.ledgerTag &&
    key l 10 == a.domain.account.key && read l.data 42 2 == 0)
  let (shard,_) ← e.derive [seed "settle",market a,zeros 2]
  let p ← RiskWire.lookup xs shard
  guard (p.account.writable && RiskWire.schema e.runtime p 88 [26,72,44,58,203,99,183,81] &&
    key p 10 == a.domain.account.key && field p 42 4 == market a && read p.data 46 2 == 0)
  return (l,p)

def pay (e : Env) (a : Accounts) (xs : List Raw) (d : Nat) : Option (Option AccountsPaid) := do
  if d = 0 then return none
  let (l,p) ← load e a xs
  let y ← LaneCashBacking.credit (funds l p) d (money a).fraction
  return some ⟨l,p,y⟩

structure Plan where
  after : Funds
  position : Rivalt.Risk.Leg
  price : Int
  index : Int
  credit : Nat
  dust : Nat
  paid : Option AccountsPaid
  used : List Key

def topUp (a : Accounts) (y : Funds) : Plan :=
  ⟨y,leg a.position,0,0,0,0,none,[]⟩

def out (a : Accounts) (x : Row) (y : Funds) (paid : Option AccountsPaid) (keys : List Key) : Plan :=
  ⟨y,settled x,x.price,x.index,(due x).toNat,LaneCashDebt.dust (due x).toNat (money a).fraction,
    paid,keys⟩

def plan (e : Env) (a : Accounts) (xs : List Raw) (t : Request) : Option Plan := do
  if t.into then
    let y ← LaneCashMove.deposit (money a) t.amount
    return topUp a y
  let (x,used) ← snapshot e a xs
  let y ← LaneCashMove.release (money a) t.amount x (policy a)
  let paid ← pay e a xs (due x).toNat
  return out a x y paid used

def journal (p : Plan) (xs : List Raw) : List Raw :=
  match p.paid with
  | none => xs
  | some t =>
    let y := t.allocation
    let l := LaneEndLedger.record t.ledger y.ledger
    let data := put t.pool.data 48 (encode 16 y.pool ++ encode 16 y.surplus ++ encode 8 y.sequence)
    Venue.Tick.replace (Venue.Tick.replace xs l) {t.pool with data}

def witnesses (p : Plan) :=
  match p.paid with
  | none => p.used
  | some t => t.ledger.account.key :: t.pool.account.key :: p.used

def destination (p : Plan) := Venue.Tick.contribution p.position p.after.cash p.after.fraction

end Program.LaneCashPlan
