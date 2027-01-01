import LaneEndWitness

namespace Program.LaneEndEvents
open Venue Wire CashAccounts CashWire
open LaneEndRule LaneEndWire
open Governance (asBytes field)
open FirmRule (Env)
open LaneEndMoney (credit)

def residual (m pos : Raw) (x y : State) : Bytes :=
  [52,26,135,1,31,242,201,31,7] ++ field m 10 32 ++ asBytes pos.account.key ++
    asBytes m.account.key ++ field m 42 32 ++ encode 8 x.money.fraction ++
    encode 16 x.money.prior ++ encode 16 y.money.prior ++ encode 8 (credit x.money) ++
    encode 8 y.money.residualSeq

def moved (slot : UInt64) (m pos : Raw) (x y : State) : Bytes :=
  movement ⟨7,key m 10,slot,UInt64.ofNat y.marginSeq,2,key m 42,pos.account.key,m.account.key,
    UInt64.ofNat x.money.lane,0,UInt64.ofNat y.money.root⟩

def budgetEvent (slot : UInt64) (budget m lane pos : Raw) (y : State) : Bytes :=
  [214,121,107,171,3,198,98,182,7] ++ encode 8 slot.toNat ++ field m 10 32 ++
    field lane 42 4 ++ asBytes lane.account.key ++ asBytes pos.account.key ++ encode 8 y.laneSeq ++
    field budget 52 8 ++ [UInt8.ofNat y.active] ++ encode 8 y.baseLimit ++
    encode 8 y.reservedBase ++ encode 8 y.money.lane ++ encode 8 y.assigned

def events (slot : UInt64) (budget m lane pos : Raw) (x y : State) : List Bytes :=
  (if x.money.fraction = 0 then [] else [residual m pos x y]) ++
  (if x.money.lane = 0 then [] else [moved slot m pos x y]) ++
  [budgetEvent slot budget m lane pos y]

theorem order (slot : UInt64) (budget m lane pos : Raw) (x y : State) :
    (events slot budget m lane pos x y).getLast? = some (budgetEvent slot budget m lane pos y) ∧
    (events slot budget m lane pos x y).length =
      (if x.money.fraction = 0 then 0 else 1) + (if x.money.lane = 0 then 0 else 1) + 1 := by
  unfold events
  split <;> split <;> exact ⟨rfl,rfl⟩

end Program.LaneEndEvents
