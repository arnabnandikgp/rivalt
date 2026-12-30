import LaneCashBacking
import LaneEndLedger

namespace Program.LaneCashWire
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (field asBytes)
open Creation (seed)
open LaneEndWire (budgetTag isoTag budgetSeeds isoSeeds domainTag)
open FirmWriteRule (record registered records)
open MakerExitRequest (marginTag marginSeeds)

def selector : Bytes := [24,31,34,149,82,249,180,0]

structure Request where
  amount : Nat
  into : Bool
  margin : Nat
  record : Nat

def terms (msg : Bytes) : Request :=
  ⟨read msg 8 8,read msg 16 1 == 1,read msg 17 8,read msg 25 8⟩

def signed (msg : Bytes) :=
  msg.take 8 == selector && 33 ≤ msg.length && read msg 16 1 ≤ 1

structure Accounts where
  owner : Raw
  domain : Raw
  registration : Raw
  margin : Raw
  lane : Raw
  position : Raw
  budget : Raw
  layout : Raw
  execution : Raw

def roles (a : Accounts) := [a.owner,a.domain,a.registration,a.margin,a.lane,
  a.position,a.budget,a.layout,a.execution]

def money (a : Accounts) : LaneCashMove.Funds :=
  ⟨read a.margin.data 83 8,read a.position.data 45 8,read a.position.data 149 8⟩

def policy (a : Accounts) : LaneCashHealth.Policy :=
  ⟨read a.lane.data 142 8,read a.lane.data 150 8,read a.position.data 137 8,
   read a.budget.data 50 2⟩

def market (a : Accounts) := field a.lane 42 4

def writable (a : Accounts) := a.margin.account.writable && a.lane.account.writable &&
  a.position.account.writable && a.execution.account.writable

def issued (e : FirmRule.Env) (a : Accounts) :=
  record e a.domain 82 domainTag && byte a.domain 8 == 7 &&
  e.address [seed "domain",field a.domain 10 2,[byte a.domain 9]] == some a.domain.account.key &&
  records e a.registration a.lane && registered e a.owner a.registration a.lane &&
  key a.registration 14 == a.domain.account.key && key a.registration 78 == a.margin.account.key

def root (e : FirmRule.Env) (a : Accounts) :=
  let m := a.margin
  record e m 1698 marginTag && read m.data 150 4 ≤ 16 && byte m 8 == 7 &&
  e.address (marginSeeds a.owner a.registration m) == some m.account.key &&
  key m 42 == a.owner.account.key && key m 10 == a.domain.account.key &&
  byte m 78 == 0 && byte m 79 == 1 && read m.data 80 2 == 0 && byte m 82 == 0 && Venue.Owner.clear m

def isolated (e : FirmRule.Env) (a : Accounts) :=
  let ip := a.position
  key a.lane 46 == ip.account.key && record e ip 157 isoTag && byte ip 8 == 7 &&
  e.address (isoSeeds a.margin a.lane ip) == some ip.account.key &&
  key ip 10 == a.margin.account.key && read ip.data 42 2 == 0 && byte ip 44 == 0 &&
  field ip 53 4 == market a && record e a.budget 76 budgetTag && byte a.budget 8 == 7 &&
  e.address (budgetSeeds a.budget a.lane) == some a.budget.account.key

def directory (e : FirmRule.Env) (a : Accounts) :=
  let l := a.layout
  let r := a.execution
  record e l 64 [251,42,132,124,43,216,240,214] && byte l 8 == 7 &&
  e.address [seed "risk_layout",market a,[byte l 9]] == some l.account.key &&
  key l 10 == a.domain.account.key && field l 42 4 == market a &&
  record e r 124 [133,201,182,206,224,111,45,168] && byte r 8 == 7 &&
  e.address [seed "exec",asBytes a.position.account.key,[byte r 9]] == some r.account.key &&
  key r 10 == a.position.account.key && key r 42 == a.domain.account.key &&
  byte r 74 == 0 && field r 75 4 == market a

def current (a : Accounts) (t : Request) :=
  read a.margin.data 101 8 == t.margin && read a.execution.data 108 8 == t.record

def bound (e : FirmRule.Env) (a : Accounts) (msg : Bytes) :=
  signed msg && decide ((roles a).map (·.account.key)).Nodup && a.owner.signer &&
    writable a && issued e a && root e a && isolated e a && directory e a &&
    current a (terms msg)

end Program.LaneCashWire
