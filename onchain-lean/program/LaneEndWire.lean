import LaneEndEffect

namespace Program.LaneEndWire
open Venue Wire CashAccounts CashWire
open LaneEndRule
open Governance (asBytes field)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (record laneSeeds)
open FirmRule (Env)

def selector (keep : Bool) : Bytes :=
  if keep then [235,73,155,155,116,172,186,236] else [31,222,97,207,150,218,47,255]

def budgetTag : Bytes := [40,78,157,206,244,6,41,70]
def isoTag : Bytes := [103,169,71,192,114,182,83,62]
def residualTag : Bytes := [115,205,174,236,228,178,15,14]
def ledgerTag : Bytes := [127,58,92,88,165,5,130,155]
def domainTag : Bytes := [167,191,231,63,146,41,115,27]

def budgetSeeds (budget lane : Raw) : List Bytes :=
  [[101,120,112,111,115,117,114,101,95,99,97,112],field lane 42 4,[0,0],[byte budget 9]]

def isoSeeds (margin lane pos : Raw) : List Bytes :=
  [[105,115,111],asBytes margin.account.key,field lane 42 4,[0,0],[byte pos 9]]

def permitted (e : Env) (o budget reg margin lane pos : Raw) :=
  o.signer && budget.account.writable && margin.account.writable && lane.account.writable &&
    pos.account.writable && record e budget 76 budgetTag && record e reg 215 MakerExitRule.tag &&
    record e margin 1698 MakerExitRequest.marginTag && record e lane 191 FirmWriteRule.laneTag &&
    record e pos 157 isoTag && read margin.data 150 4 ≤ 16 &&
    e.address (budgetSeeds budget lane) == some budget.account.key && byte budget 8 == 7 &&
    e.address (registrationSeeds reg) == some reg.account.key && key reg 46 == o.account.key &&
    key reg 78 == margin.account.key && byte reg 8 == 7 && byte reg 214 == 1 &&
    e.address (marginSeeds o reg margin) == some margin.account.key &&
    key margin 42 == o.account.key && byte margin 8 == 7 && byte margin 79 == 1 &&
    byte margin 82 == 0 && key margin 10 == key reg 14 &&
    e.address (laneSeeds reg lane) == some lane.account.key && key lane 10 == reg.account.key &&
    key lane 46 == pos.account.key && byte lane 8 == 7 &&
    e.address (isoSeeds margin lane pos) == some pos.account.key && key pos 10 == margin.account.key &&
    byte pos 8 == 7 && read pos.data 53 4 == read lane.data 42 4

def initial (budget margin lane pos : Raw) (prior residualSeq : Nat)
    (ledger : LaneEndCredit.Ledger) : State :=
  {active := (byte lane 190).toNat
   closed := byte pos 44 != 0
   session := read margin.data (154+96*read margin.data 150 4) 8
   reservedBase := read lane.data 150 8
   lots := RiskWire.signed pos.data 57 8
   basis := RiskWire.signed pos.data 65 16
   checkpoint := RiskWire.signed pos.data 81 16
   trading := RiskWire.signed pos.data 97 16
   funding := RiskWire.signed pos.data 113 16
   reservedCash := read pos.data 137 8
   orders := read pos.data 145 4
   shard := read margin.data 80 2
   assigned := read budget.data 60 8
   baseLimit := read lane.data 142 8
   budgetSeq := read budget.data 68 8
   children := read margin.data 99 2
   generation := read pos.data 129 8
   marginSeq := read margin.data 101 8
   depthEpoch := read lane.data 158 8
   laneSeq := read lane.data 166 8
   money := ⟨read margin.data 83 8,read pos.data 45 8,read pos.data 149 8,prior,residualSeq,ledger⟩}

def set (a : Raw) (i n v : Nat) := {a with data := put a.data i (encode n v)}

def writeBudget (budget : Raw) (y : State) :=
  set (set budget 60 8 y.assigned) 68 8 y.budgetSeq

def writeMargin (margin : Raw) (y : State) :=
  set (set (set margin 83 8 y.money.root) 99 2 y.children) 101 8 y.marginSeq

def writeLane (lane : Raw) (y : State) :=
  set (set (set (set lane 142 8 y.baseLimit) 158 8 y.depthEpoch) 166 8 y.laneSeq) 190 1 y.active

def writePos (pos : Raw) (y : State) :=
  set (set (set (set pos 44 1 (if y.closed then 1 else 0)) 45 8 y.money.lane)
    129 8 y.generation) 149 8 y.money.fraction

end Program.LaneEndWire
