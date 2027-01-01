import BackstopReleaseRule

namespace Program.BackstopReleaseReceipt
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open Governance (asBytes field)
open LaneEndRule (State settle room)
open LaneEndWitness (Extra)
open BackstopReleaseRule
variable {f : Fixed} {z : Extra} {y : State} {slot : UInt64}

open LaneEndMoney (credit funded)
open LaneEndCredit (total)
variable {logs : List Bytes}

theorem accepted :
    attempt rt slot msg (f.list rest) = (some out,logs) ↔
      approved rt msg f rest ∧ ∃ z y, choice rt f rest = some z ∧ settle (state f z) false = some y ∧
      out = outputs f rest z y ∧ logs = events slot f (state f z) y := by
  cases f
  unfold attempt Fixed.list
  simp only [Id.run,pure]
  split
  · rename_i ok
    rw [and_iff_right ok]
    split
    · rename_i z select
      rw [select]
      split
      · rename_i y op
        simp [op,eq_comm]
      · rename_i no
        simp at no
        simp [no]
    · rename_i no
      simp at no
      simp [no]
  · rename_i no
    simp [no]

theorem shape (op : attempt rt slot msg rows = (some out,logs)) :
    ∃ f rest, rows = Fixed.list f rest ∧ approved rt msg f rest ∧
      ∃ z y, choice rt f rest = some z ∧ settle (state f z) false = some y ∧
      out = outputs f rest z y ∧ logs = events slot f (state f z) y := by
  match rows with
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] => simp [attempt] at op
  | o::m::c::p::r::b::tail =>
    exact ⟨⟨o,m,c,p,r,b⟩,tail,rfl,(accepted (f:=⟨o,m,c,p,r,b⟩)).mp op⟩

structure Effect (f : Fixed) (z : Extra) (y : State) : Prop where
  backing : funded y.money = funded (state f z).money
  movement : y.money.root = (state f z).money.root + (state f z).money.lane + credit (state f z).money
  drained : y.money.lane = 0 ∧ y.money.fraction = 0
  ledger : total y.money.ledger = total z.ledger
  active : y.money.ledger.active = z.ledger.active + credit (state f z).money
  settlement : y.money.ledger.settlement + credit (state f z).money = z.ledger.settlement
  fees : y.money.ledger.fees = z.ledger.fees
  capacity : y.assigned + read f.capacity.raw.data 78 8 = read f.budget.raw.data 60 8
  children : y.children+1 = read f.margin.raw.data 99 2
  budget : y.budgetSeq = read f.budget.raw.data 68 8 + 1 ∧ y.budgetSeq < 2^64
  generation : y.generation = read f.position.raw.data 129 8 + 1 ∧ y.generation < 2^64
  margin : y.marginSeq = read f.margin.raw.data 101 8 + 1 ∧ y.marginSeq < 2^64
  revision : y.laneSeq = read f.capacity.raw.data 119 8 + 1 ∧ y.laneSeq < 2^64
  retired : y.active = 0 ∧ y.closed = true ∧ settle y false = none

theorem effect (op : settle (state f z) false = some y) : Effect f z y := by
  obtain ⟨a,b,c,d,e,g,h,i⟩ := LaneEndEffect.capital op
  obtain ⟨cap,next,_⟩ := LaneEndEffect.budget op
  obtain ⟨budget,pos,seq,room,_,_,rev,ok⟩ := LaneEndRule.checked op
  obtain ⟨inactive,closed,children,gen,_,_,done⟩ := LaneEndEffect.close op false
  exact ⟨a,b,⟨c,d⟩,i,e,g,h,cap,children,⟨next,(budget rfl).2⟩,⟨gen,(pos rfl).2⟩,
    ⟨seq,room⟩,⟨rev,ok⟩,inactive,closed,done⟩

theorem order (slot : UInt64) (f : Fixed) (x y : State) :
    (events slot f x y).getLast? = some (published f y) ∧
    (events slot f x y).length =
      (if x.money.fraction = 0 then 0 else 1) + (if x.money.lane = 0 then 0 else 1) + 1 := by
  unfold events
  split <;> split <;> exact ⟨rfl,rfl⟩

theorem maturityAndFinality (op : attempt rt slot msg rows = (some out,logs)) :
    ∃ f rest z y, rows = Fixed.list f rest ∧ out = outputs f rest z y ∧
    0 < maturity f.capacity.raw ∧ maturity f.capacity.raw ≤ rt.now ∧
    Effect f z y ∧ logs.getLast? = some (published f y) := by
  obtain ⟨a,tail,pre,⟨_,_,_,_,_,endPos,mature,_⟩,b,c,_,done,rfl,rfl⟩ := shape op
  exact ⟨a,tail,b,c,pre,rfl,endPos,mature,effect done,(order ..).1⟩

end Program.BackstopReleaseReceipt
