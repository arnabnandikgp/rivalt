import CancelWalkDecision

namespace Program.CancelWalkResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book Ordered)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Located Mapped marks)
open PlacementCrossVisit (ordinal)
open PlacementCrossPosition (valid)
open PlacementPreview (sound)
open PlacementCrossFrame (pos)
open CancelHealth (exposed)
open CancelKeeperBalance (Balance)
open CollectSequence (bind refused)

variable {b : Book} {s t u : SvmState} {keys next : List Key} {xs ys : List Row}
    {cash i n k : Nat} {bad : Bool} {risk : Raw} {a : Ptr}
open CancelWalkFrame (Effect State)

open CancelWalkPrefix (rows used broken Ready Built Initial)
open CancelWalkDecision (eligible evaluate covers)
open CancelWalkGroups (walk)
variable {base : SvmState} {amount count total size : Ptr} {done : Bool}

def run (ctx ma amount count total size : Ptr) : SolanaM Bool := do
  walk ctx ma amount count
  evaluate ctx amount total size

def Granted (b : Book) (n : Nat) (amount total : Ptr) (done : Bool) :=
  Ready b n ∧ eligible b n amount total ∧ done = covers b n

theorem result (h : Initial b base count.toNat) (num : size.toNat = b.xs.length) :
    ((∃ t, run b.ctx b.p amount count total size base = .ok done t) ↔
      Granted b count.toNat amount total done) ∧
    (∀ t, run b.ctx b.p amount count total size base = .ok done t →
      Effect b base t (240*count.toNat)) := by
  have all := CancelWalkGroups.checked (amount:=amount) h
  have reached {t : SvmState} (ok : run b.ctx b.p amount count total size base = .ok done t) :
      Granted b count.toNat amount total done ∧ Effect b base t (240*count.toNat) := by
    rw [run,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨s,walked,yes⟩ := ok
    obtain ⟨ready,built⟩ := all.committed walked
    have test := CancelWalkDecision.result (done:=done) (total:=total) built h.high h.cap num
    exact ⟨⟨ready,test.1.mp ⟨_,yes⟩⟩,built.frame.follow (test.2 _ yes)⟩
  refine ⟨⟨fun ⟨_,ok⟩ => (reached ok).1,?_⟩,fun _ pass => (reached pass).2⟩
  rintro ⟨ready,legal⟩
  obtain ⟨s,walked⟩ := all.complete ready
  have built := (all.committed walked).2
  rw [run,bind walked]
  exact (CancelWalkDecision.result built h.high h.cap num).1.mpr legal

theorem split (ctx ma amount count total size : Ptr) :
    run ctx ma amount count total size = (do
      storeU64 ctx 80 0
      CancelKeeperTotals.start (ctx+160) amount
      CancelKeeperWalk.group ctx ma count 0
      CancelKeeperWalk.group ctx ma count 4
      CancelKeeperWalk.group ctx ma count 8
      CancelKeeperWalk.group ctx ma count 12
      CancelKeeperRow.assess (ctx+160) amount total ((← loadU64 ctx 16) == 0)
        ((← loadU64 ctx 80) != 0)
      return PlacementExtras.complete size (← loadU64 ctx 32)) := by
  simp only [run,walk,evaluate,GovernRole.assoc]

/-- There is no silent drop of a malformed row on a successful walk.
Rows enter the health test exactly once, in increasing market order. -/
theorem portfolio (ok : Granted b n amount total done) :
    CollectRows.Parsed b n (rows b n) ∧ (rows b n).length = n ∧
    ∀ i < n, Ordered b i :=
  ⟨(CancelWalkDecision.exactRows ok.1).1,(CancelWalkDecision.exactRows ok.1).2,ok.2.1.1.2.2⟩

end Program.CancelWalkResult
