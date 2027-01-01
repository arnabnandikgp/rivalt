import LaneEndEvents

namespace Program.LaneEndHost
open Venue Wire CashAccounts CashWire
open LaneEndRule LaneEndWire
open Governance (asBytes field)
open FirmRule (Env)
open LaneEndMoney (credit)
open LaneEndWitness (Extra)
open LaneEndEvents (events residual)

structure Request where
  owner : Raw
  budget : Raw
  reg : Raw
  margin : Raw
  lane : Raw
  pos : Raw
  extra : List Raw
  witnesses : Extra
  keep : Bool

def state (r : Request) :=
  initial r.budget r.margin r.lane r.pos r.witnesses.prior r.witnesses.sequence r.witnesses.ledger

def prepare (e : Env) (find : List Bytes → Option Key) (ix : Bytes) (accounts : List Raw) :
    Option Request := do
  let o::budget::reg::margin::lane::pos::extra := accounts | none
  let keep := ix.take 8 == selector true
  guard (keep || ix.take 8 == selector false)
  guard (accounts.map (·.account.key) |>.Nodup)
  guard (permitted e o budget reg margin lane pos)
  let w ← LaneEndWitness.read e find margin pos extra
  return ⟨o,budget,reg,margin,lane,pos,extra,w,keep⟩

def outputs (r : Request) (y : State) : List Raw :=
  [r.owner,writeBudget r.budget y,r.reg,writeMargin r.margin y,writeLane r.lane y,writePos r.pos y] ++
    r.extra.map (LaneEndWitness.write r.witnesses y)

def run (e : Env) (find : List Bytes → Option Key) (ix : Bytes) (accounts : List Raw) :
    Option (List Raw × List Bytes) := do
  let r ← prepare e find ix accounts
  let y ← settle (state r) r.keep
  return (outputs r y,events e.slot r.budget r.margin r.lane r.pos (state r) y)

/- The residual event precedes the last counter and cash checks.
A failed attempt never contributes events to the committed ledger. -/
def attempted (e : Env) (find : List Bytes → Option Key) (ix : Bytes) (accounts : List Raw) :
    List Bytes := Id.run do
  let some r := prepare e find ix accounts | return []
  let x := state r
  let some y := settle x r.keep | do
    unless withdrawable x r.keep && x.money.fraction != 0 && x.money.residualSeq+1 < 2^64 do return []
    let n := credit x.money
    unless n == 0 || x.money.root+n ≤ LaneEndCredit.limit do return []
    let some l := LaneEndCredit.pay x.money.ledger n | return []
    return [residual r.margin r.pos x (changed x r.keep (LaneEndMoney.changed x.money l))]
  return events e.slot r.budget r.margin r.lane r.pos x y

variable {e : Env} {find : List Bytes → Option Key} {ix : Bytes} {accounts post : List Raw}
    {logs : List Bytes}

theorem accepted :
    run e find ix accounts = some (post,logs) ↔
      ∃ r y, prepare e find ix accounts = some r ∧ settle (state r) r.keep = some y ∧
        outputs r y = post ∧ events e.slot r.budget r.margin r.lane r.pos (state r) y = logs := by
  simp [run,Option.bind_eq_some_iff]

theorem attemptedOnSuccess (ok : run e find ix accounts = some (post,logs)) :
    attempted e find ix accounts = logs := by
  obtain ⟨r,y,req,done,rfl,rfl⟩ := accepted.mp ok
  simp [attempted,req,done]

end Program.LaneEndHost
