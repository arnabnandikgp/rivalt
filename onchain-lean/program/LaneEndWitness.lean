import LaneEndWire

namespace Program.LaneEndWitness
open Venue Wire CashAccounts CashWire
open LaneEndRule LaneEndWire
open Governance (asBytes field)
open FirmRule (Env)
open LaneEndMoney (credit)

def residualSeeds (m : Raw) : List Bytes :=
  [[116,114,97,100,101,114,95,114,101,115,105,100,117,97,108],field m 10 32,field m 42 32,[0,0]]

def domainSeeds (d : Raw) : List Bytes := [[100,111,109,97,105,110],field d 10 2]
def ledgerSeeds (d : Raw) : List Bytes := [[99,97,115,104],field d 10 2,[0,0]]

structure Extra where
  prior : Nat
  sequence : Nat
  ledger : LaneEndCredit.Ledger
  residual : Option Key
  cash : Option Key

def empty : Extra := ⟨0,0,⟨0,0,0,0⟩,none,none⟩

def read (e : Env) (find : List Bytes → Option Key) (m pos : Raw) (xs : List Raw) :
    Option Extra := do
  let f := Wire.read pos.data 149 8
  if f = 0 then
    guard xs.isEmpty
    return empty
  let id ← find (residualSeeds m)
  let r ← RiskWire.lookup xs id
  guard (r.account.writable && !r.executable && FirmWriteRule.record e r 100 residualTag &&
    byte r 8 == 7 && key r 10 == key m 10 && key r 42 == key m 42 && Wire.read r.data 74 2 == 0)
  let prior := Wire.read r.data 76 16
  let seq := Wire.read r.data 92 8
  guard (prior < LaneEndCredit.unit)
  if LaneEndCredit.carry prior f = 0 then
    guard (xs.length == 1)
    return {empty with prior := prior, sequence := seq, residual := some id}
  let d ← RiskWire.lookup xs (key m 10)
  guard (!d.executable && FirmWriteRule.record e d 82 domainTag && byte d 8 == 7 &&
    find (domainSeeds d) == some d.account.key)
  let lid ← find (ledgerSeeds d)
  let l ← RiskWire.lookup xs lid
  guard (l.account.writable && !l.executable && FirmWriteRule.record e l 76 ledgerTag &&
    byte l 8 == 7 && key l 10 == key m 10 && Wire.read l.data 42 2 == 0 && xs.length == 3 &&
    id != d.account.key && lid != id && lid != d.account.key)
  return ⟨prior,seq,⟨Wire.read l.data 44 8,Wire.read l.data 52 8,Wire.read l.data 60 8,
    Wire.read l.data 68 8⟩,some id,some lid⟩

def write (q : Extra) (y : State) (a : Raw) :=
  if some a.account.key = q.residual then
    set (set a 76 16 y.money.prior) 92 8 y.money.residualSeq
  else if some a.account.key = q.cash then
    let l := y.money.ledger
    set (set (set a 44 8 l.active) 60 8 l.settlement) 68 8 l.sequence
  else a

theorem noFraction {e : Env} {find : List Bytes → Option Key} {m pos : Raw} {xs : List Raw}
    (z : Wire.read pos.data 149 8 = 0) :
    read e find m pos xs = some empty ↔ xs = [] := by
  cases xs <;> simp [read,z,guard,Option.bind_eq_some_iff]

theorem other {x : Extra} {y : State} {a : Raw} (r : some a.account.key ≠ x.residual)
    (l : some a.account.key ≠ x.cash) : write x y a = a := by
  simp [write,r,l]

end Program.LaneEndWitness
