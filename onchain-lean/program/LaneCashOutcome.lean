import LaneCashEvents

namespace Program.LaneCashOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}

open LaneCashEvents (revision laneRevision marginRevision)
open LaneEndWire (set)

def position (a : Accounts) (p : Plan) :=
  let x := p.position
  let data := put (put (put a.position.data 45 (encode 8 p.after.cash)) 81
    (Cross.enc 16 x.checkpoint ++ Cross.enc 16 x.trading ++ Cross.enc 16 x.funding))
    149 (encode 8 p.after.fraction)
  {a.position with data}

def margin (a : Accounts) (p : Plan) :=
  set (set a.margin 83 8 p.after.free) 101 8 (marginRevision a)

def record (a : Accounts) (location : Bytes) :=
  set {a.execution with data := put a.execution.data 81 location} 108 8 (revision a)

def updated (a : Accounts) (p : Plan) (location : Bytes) : Accounts :=
  {a with
    margin := margin a p
    position := position a p
    lane := set a.lane 166 8 (laneRevision a)
    execution := record a location}

theorem outside (a : Accounts) (p : Plan) (loc : Bytes) :
    let b := updated a p loc
    b.owner = a.owner ∧ b.domain = a.domain ∧ b.registration = a.registration ∧
    b.budget = a.budget ∧ b.layout = a.layout ∧
    (roles b).map (·.account) = (roles a).map (·.account) :=
  ⟨rfl,rfl,rfl,rfl,rfl,rfl⟩

theorem journalFrame (p : Plan) (xs : List Raw) (r : Raw) (present : r ∈ xs)
    (other : r.account.key ∉ witnesses p) : r ∈ journal p xs := by
  unfold journal
  cases hp : p.paid with
  | none => exact present
  | some pair =>
    simp only [witnesses,hp,List.mem_cons,not_or] at other
    exact Venue.Tick.outside (Venue.Tick.outside present other.1) other.2.1

theorem journalSize (p : Plan) (xs : List Raw) : (journal p xs).length = xs.length := by
  unfold journal
  split <;> simp [Venue.Tick.replace]

theorem whole (ok : plan e a xs t = some p) (before : LaneCashPrior.valid e a xs) :
    (LaneCashPrior.origin a).cash / Portfolio.unit = ((money a).cash : Int) ∧
    (destination p).cash / Portfolio.unit = (p.after.cash : Int) := by
  have h := (LaneCashPrior.funded before).2.2.1
  have k := (LaneCashHealth.funded_iff _ _ |>.mp
    (LaneCashEffects.invariant ok).2.2.2.2.2.1).2.1
  unfold LaneEndCredit.unit at h k
  simp only [LaneCashPrior.origin,destination,Venue.Tick.contribution,Portfolio.unit]
  omega

end Program.LaneCashOutcome
