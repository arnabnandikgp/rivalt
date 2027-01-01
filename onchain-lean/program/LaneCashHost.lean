import LaneCashOutcome

namespace Program.LaneCashHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire
open LaneCashPlan
open Governance (Env field asBytes)
open LaneCashMove (Funds)
open Portfolio (Row due settled)
open Venue.Release (leg)
variable {a : Accounts} {e : Env} {xs : List Raw} {p : Plan} {t : Request}

open LaneCashPrior (origin orders)
open LaneCashEvents (revision marginRevision laneRevision first membership last)
open LaneCashOutcome (updated)

structure Runtime where
  venue : Env
  address : List Bytes → Option Key

def clearing (rt : Runtime) : FirmRule.Env :=
  ⟨rt.venue.runtime.clearing,rt.address,UInt64.ofNat rt.venue.clock.slot,
    UInt64.ofNat (BitVec.ofInt 64 rt.venue.clock.time).toNat⟩

def fixed (a : Accounts) := [a.margin,a.lane,a.position,a.execution].map (·.account.key)

def separate (a : Accounts) (xs : List Raw) :=
  xs.length ≤ 64 && decide (xs.map (·.account.key)).Nodup &&
    xs.all (fun x => !(fixed a).contains x.account.key)

/-- Read-only prefix aliases in the tail cannot satisfy a witness, but
may survive until the final account-use check. -/
def prepare (rt : Runtime) (a : Accounts) (xs : List Raw) (msg : Bytes) : Option Plan := do
  guard (bound (clearing rt) a msg && separate a xs && LaneCashPrior.valid rt.venue a xs)
  let next ← plan rt.venue a xs (terms msg)
  guard (revision a < 2^64)
  return next

def placement (e : Env) (a : Accounts) (xs : List Raw) (p : Plan) : Option Venue.Tick.Change := do
  guard ((policy a).reservedCash == 0 || orders a)
  let result ← Venue.Tick.migrate e a.layout a.execution (journal p xs)
    (origin a) (destination p) (orders a)
  guard (Cross.accountSet xs (result.used ++ witnesses p))
  return result

def room (a : Accounts) := laneRevision a < 2^64 && marginRevision a < 2^64

structure Receipt where
  rows : List Raw
  events : List Bytes
  committed : Bool

def revert (rows : List Raw) (events : List Bytes) : Receipt := ⟨rows,events,false⟩

def early (a : Accounts) (p : Plan) (dest : Bytes) := first a p ++ [membership a p dest]

def commit (e : Env) (a : Accounts) (p : Plan) (t : Request) (c : Venue.Tick.Change) : Receipt :=
  ⟨roles (updated a p c.location) ++ c.pages,
    early a p c.location ++ last a p t e.clock.slot,true⟩

def attempt (rt : Runtime) (a : Accounts) (xs : List Raw) (msg : Bytes) : Receipt :=
  match prepare rt a xs msg with
  | none => revert (roles a ++ xs) []
  | some y =>
    match placement rt.venue a xs y with
    | none => revert (roles a ++ xs) (first a y)
    | some c =>
      if room a then commit rt.venue a y (terms msg) c
      else revert (roles a ++ xs) (early a y c.location)

def execute (rt : Runtime) (msg : Bytes) (rows : List Raw) : Receipt :=
  match rows with
  | o::d::r::m::l::ip::b::layout::rec::xs =>
    attempt rt ⟨o,d,r,m,l,ip,b,layout,rec⟩ xs msg
  | _ => revert rows []

def logs (r : Receipt) := if r.committed then r.events else []

end Program.LaneCashHost
