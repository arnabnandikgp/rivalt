import CrossDeficitEligible
import MakerClock

namespace Program.CrossDeficitOpening
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CollectSequence (bind refused)
open CrossDeficitWire (Slots)
open CrossDeficitSteps (start eligible setup body)
open CrossDeficitEligible (Decision)
open BankTrace (Silent)
variable {s t u v : SvmState} {ctx ma acct cash n : Ptr} {q : Slots}

theorem market (ctx d pid base n clock : Ptr) (s : SvmState) :
    ∃ u, PlacementMarkets.setup ctx d pid base n clock s = .ok () u ∧ traceOf u = traceOf s :=
  ⟨_,rfl,rfl⟩

theorem totals (ctx cash : Ptr) (s : SvmState) :
    ∃ u, CancelKeeperTotals.start ctx cash s = .ok () u ∧ traceOf u = traceOf s :=
  ⟨_,rfl,rfl⟩

theorem stamped (clock : ObserveTime.Place (MakerClock.ptr s)) (q : Slots) (ctx n ma : Ptr) :
    ∃ cash t, start q ctx n ma s = .ok cash t ∧ traceOf t = traceOf s := by
  have alloc : stackAlloc 40 s = .ok (MakerClock.ptr s) (MakerClock.start s) := rfl
  obtain ⟨op,rd⟩ := ObserveTime.read (s:=MakerClock.start s)
    (c:=⟨s.slot.toNat,s.unixTimestamp.toBitVec.toInt⟩) clock rfl rfl
  have ok : Owner.check ((0:Ptr) == 0) (ObserveTime.stamp (MakerClock.start s) (MakerClock.ptr s)) = .ok () (ObserveTime.stamp (MakerClock.start s) (MakerClock.ptr s)) := rfl
  rw [start,bind alloc,bind op,bind ok]
  obtain ⟨u,marketOp,unchanged⟩ := market ctx q.domain q.pid q.first n (MakerClock.ptr s)
    (ObserveTime.stamp (MakerClock.start s) (MakerClock.ptr s))
  rw [bind marketOp,bind (RouteRule.wordLoad ..)]
  obtain ⟨v,totalOp,still⟩ := totals (ctx+160) (u.readU64 (ma+83)) u
  rw [bind totalOp]
  exact ⟨_,_,rfl,still.trans (unchanged.trans rd.quiet)⟩

theorem silent (ctx ma acct cash : Ptr) : Silent (eligible ctx ma acct cash) := by
  unfold eligible
  repeat
    first
    | apply BankTrace.bind (BankTrace.require _ _) <;> intro _
    | apply BankTrace.bind (fun _ => rfl) <;> intro _
  exact fun _ => rfl

theorem denied (h : Decision s ctx ma acct cash b xs) (bad : ¬admissible b xs) :
    ∃ code t, eligible ctx ma acct cash s = .err code t ∧ traceOf t = traceOf s := by
  cases op : eligible ctx ma acct cash s with
  | ok prev u => exact (bad ((CrossDeficitEligible.accepted h).mp op).1).elim
  | err code u =>
    have quiet := silent ctx ma acct cash s
    rw [op] at quiet
    exact ⟨code,u,rfl,quiet⟩

theorem prepare (ctx prev : Ptr) (s : SvmState) :
    ∃ u, setup ctx prev s = .ok () u ∧ traceOf u = traceOf s :=
  ⟨_,rfl,rfl⟩

end Program.CrossDeficitOpening
