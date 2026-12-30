import LaneCashEffects

namespace Program.LaneCashEvents
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}

open Cross (enc)
open LaneCashPrior (origin)

def revision (a : Accounts) := read a.execution.data 108 8 + 1
def laneRevision (a : Accounts) := read a.lane.data 166 8 + 1
def marginRevision (a : Accounts) := read a.margin.data 101 8 + 1

def changed (a : Accounts) (p : Plan) :=
  let prev := leg a.position
  prev.checkpoint != p.position.checkpoint || prev.trading != p.position.trading ||
    prev.funding != p.position.funding || p.paid.isSome

def claim (a : Accounts) (p : Plan) : Bytes :=
  [23,183,96,46,212,238,227,195,7] ++ asBytes a.domain.account.key ++ market a ++
    asBytes a.position.account.key ++ asBytes a.owner.account.key ++ encode 8 (revision a) ++
    field a.position 129 8 ++ field a.position 57 8 ++ enc 16 p.price ++ enc 16 p.index ++
    enc 16 p.position.basis ++ enc 16 p.position.checkpoint ++ enc 16 p.position.trading ++
    enc 16 p.position.funding ++ encode 8 p.after.cash ++ encode 16 p.credit ++
    encode 16 p.dust ++ match p.paid with
      | none => [0]
      | some pair => [1] ++ encode 8 pair.allocation.sequence

def fraction (a : Accounts) (p : Plan) : Bytes :=
  [33,13,99,71,158,66,242,163,7] ++ asBytes a.domain.account.key ++
    asBytes a.position.account.key ++ market a ++ field a.position 129 8 ++
    field a.position 149 8 ++ encode 8 p.after.fraction ++ encode 8 (revision a)

def membership (a : Accounts) (p : Plan) (dest : Bytes) :=
  Venue.Release.changeLog a.domain a.layout a.execution (UInt64.ofNat (revision a))
    (origin a) (destination p) dest

def transfer (a : Accounts) (t : Request) (p : Plan) (slot : Nat) :=
  let m := a.margin.account.key
  let ip := a.position.account.key
  movement ⟨7,a.domain.account.key,UInt64.ofNat slot,UInt64.ofNat (marginRevision a),2,
    a.owner.account.key,if t.into then m else ip,if t.into then ip else m,UInt64.ofNat t.amount,
    UInt64.ofNat (if t.into then p.after.free else p.after.cash),
    UInt64.ofNat (if t.into then p.after.cash else p.after.free)⟩

def budget (a : Accounts) (p : Plan) (slot : Nat) : Bytes :=
  [214,121,107,171,3,198,98,182,7] ++ encode 8 slot ++ asBytes a.domain.account.key ++
    market a ++ asBytes a.lane.account.key ++ asBytes a.position.account.key ++
    encode 8 (laneRevision a) ++ field a.budget 52 8 ++ [byte a.lane 190] ++
    field a.lane 142 16 ++ encode 8 p.after.cash ++ field a.budget 60 8

def first (a : Accounts) (p : Plan) := if changed a p then [claim a p] else []
def last (a : Accounts) (p : Plan) (t : Request) (slot : Nat) :=
  (if p.after.fraction = (money a).fraction then [] else [fraction a p]) ++
    [transfer a t p slot,budget a p slot]

theorem mandatory (ok : plan e a xs t = some p) (debit : 0 < p.credit) :
    first a p = [claim a p] := by
  obtain ⟨_,_,_,_,_,paid,_⟩ := LaneCashEffects.required ok debit
  simp [first,changed,paid]

theorem deposit (ok : plan e a xs t = some p) (dir : t.into = true) (slot : Nat) :
    first a p = [] ∧ last a p t slot = [transfer a t p slot,budget a p slot] := by
  rcases LaneCashSelection.decision.mp ok with ⟨_,y,h,rfl⟩|⟨out,_⟩
  · have frac := (LaneCashMove.preserved h).2.2.2.1
    simp [first,changed,topUp,last,frac]
  · simp [dir] at out

theorem order (a : Accounts) (p : Plan) (t : Request) (slot : Nat) (dest : Bytes) :
    let logs := first a p ++ [membership a p dest] ++ last a p t slot
    logs.getLast? = some (budget a p slot) ∧
    logs.length = (if changed a p then 1 else 0) + 1 +
        (if p.after.fraction = (money a).fraction then 0 else 1) + 2 := by
  unfold first last
  split <;> split <;> simp

end Program.LaneCashEvents
