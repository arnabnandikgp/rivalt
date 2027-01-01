import PlacementTickReceipt

namespace Program.PlacementBefore
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind refused)
open TickMemberWeight (Words member)
open TickMemberFrame (Separate)
open TickMemberRead (orders)
open Venue.Release (leg)
open WideMemory (value Fits)
open WideDivide (pack)
variable {s t u v w : SvmState} {ctx ip r l dst q cash fraction scale : Ptr} {raw : Raw}

open PlacementMemberSource (Source Sized inputs)
open TickMemberFunds (allowed)
open TickMemberImage (LocationOK Image)
open TickMemberTag (tag)

open PlacementMemberWidth (Eligible)
open TickBefore (check indexed)
open TickMemberRoute (branch)
open LaneCashPriorImage (make)

open PlacementTickWindow (Below)
open PlacementMemberKeep (Local)
open PlacementMemberDecision (Valid Built kind)
open PlacementTickVisit (Visited)
open CollectView (View)
variable {extra : List Raw} {prior : List Key}

def cost (raw : Raw) : Nat := if kind raw = 1 then 96 else 0

theorem frame (built : Built s t ctx ip l raw) (hi : ctx.toNat+424 ≤ 0x400000000) :
    Local s t ctx (cost raw) := by
  obtain ⟨_,image⟩ := built
  apply PlacementMemberKeep.member _ hi
  unfold cost kind tag
  split at image
  · next pending => simp only [pending,ite_true,show (2:UInt8) ≠ 1 by decide,ite_false];exact image.1
  · next free =>
    split at image
    · next flat => simp only [free,flat,ite_true];exact image.1
    · next live => simp only [free,live];exact image.1

def After (s t u : SvmState) (ctx r : Ptr) (raw : Raw) (extra : List Raw) (prior : List Key) :=
  Below s u ctx ∧
    if kind raw = 1 then ∃ a k row, Visited t u ctx r a extra prior k row
    else u = t ∧ View u ctx extra prior

variable (h : Source s ctx ip raw) (apart : ctx.toNat+424 ≤ r.toNat)
    (endAt : r.toNat+124 ≤ 2^64) (pre : View s ctx extra prior)
    (hi : ctx.toNat+424 ≤ 0x400000000) (room : 336 ≤ s.stackSp.toNat)
include h apart endAt pre hi room

theorem success (op : Tick.before ctx r ip l s = .ok () u) :
    Valid s ip r l raw ∧ ∃ t, make ctx ip l s s = .ok () t ∧ Built s t ctx ip l raw ∧
      After s t u ctx r raw extra prior := by
  obtain ⟨valid,t,run,built,step⟩ := (PlacementMemberDecision.decision h apart endAt).mp op
  have f := frame built hi
  have input := PlacementMemberKeep.view pre hi f
  have first := PlacementMemberKeep.below f pre.lo
  refine ⟨valid,t,run,built,?_⟩
  unfold After
  by_cases live : kind raw = 1
  · rw [ite_eq_left live] at step ⊢
    have lev := f.level
    rw [cost,ite_eq_left live] at lev
    obtain ⟨a,k,row,visit⟩ := PlacementTickReceipt.passed input hi (by omega) step
    have last := visit.below
    exact ⟨⟨Nat.le_trans last.stack first.stack,
      fun j ge => (last.keep j ge).trans (first.keep j ge),last.quiet.trans first.quiet⟩,
      a,k,row,visit⟩
  · rw [ite_eq_right live] at step ⊢
    cases step
    exact ⟨first,rfl,input⟩

end Program.PlacementBefore
