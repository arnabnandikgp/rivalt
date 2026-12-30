import LaneEndField

namespace Program.LaneEndReceipt
open Venue Wire CashAccounts CashWire
open LaneEndRule LaneEndWire
open Governance (asBytes field)
open FirmRule (Env)
open LaneEndMoney (credit)
open LaneEndHost (Request state outputs prepare)
open LaneEndEvents (events)

variable {e : Env} {find : List Bytes → Option Key} {ix : Bytes} {accounts post : List Raw}
    {logs : List Bytes} {r : Request} {y : State}

theorem posSize (ok : prepare e find ix accounts = some r) :
    r.pos.data.length = 157 := by
  unfold prepare at ok
  split at ok
  · simp [permitted,FirmWriteRule.record,guard,Option.bind_eq_some_iff] at ok
    grind
  · contradiction

structure Effect (r : Request) (y : State) : Prop where
  assets : LaneEndMoney.funded y.money = LaneEndMoney.funded (state r).money
  disjoint : LaneEndCredit.total y.money.ledger = LaneEndCredit.total (state r).money.ledger
  capacity : y.assigned + returned (state r) = (state r).assigned
  claims : RiskWire.signed (writePos r.pos y).data 97 16 = RiskWire.signed r.pos.data 97 16 ∧
    RiskWire.signed (writePos r.pos y).data 113 16 = RiskWire.signed r.pos.data 113 16
  market : read (writePos r.pos y).data 53 4 = read r.pos.data 53 4
  account : (writePos r.pos y).account = r.pos.account
  position : (writePos r.pos y).data.length = 157 ∧ read (writePos r.pos y).data 45 8 = 0 ∧
    read (writePos r.pos y).data 149 8 = 0 ∧ byte (writePos r.pos y) 44 = (if y.closed then 1 else 0)
  noRepeat : settle y true = none ∧ settle y false = none

theorem closed (req : prepare e find ix accounts = some r) (ok : settle (state r) r.keep = some y) :
    Effect r y := by
  obtain ⟨assets,_,cash,frac,_,_,_,total⟩ := LaneEndEffect.capital ok
  obtain ⟨trading,funding,market,id⟩ := LaneEndField.claims (posSize req) y
  refine ⟨assets,total,(LaneEndEffect.budget ok).1,⟨trading,funding⟩,market,id,
    LaneEndField.cleared (posSize req) cash frac,?_⟩
  cases mode : r.keep <;> rw [mode] at ok
  · exact ⟨(LaneEndEffect.close ok true).2.2.2.2.2.2,(LaneEndEffect.close ok false).2.2.2.2.2.2⟩
  · exact (LaneEndEffect.claimOnly ok).2.2.2.2.2.2

theorem effect (ok : LaneEndHost.run e find ix accounts = some (post,logs)) :
    ∃ r y, prepare e find ix accounts = some r ∧ settle (state r) r.keep = some y ∧
      post = outputs r y ∧ logs = events e.slot r.budget r.margin r.lane r.pos (state r) y ∧
      Effect r y := by
  obtain ⟨r,y,req,done,rfl,rfl⟩ := LaneEndHost.accepted.mp ok
  exact ⟨_,_,req,done,rfl,rfl,closed req done⟩

end Program.LaneEndReceipt
