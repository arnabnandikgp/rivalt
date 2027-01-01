import BackstopReleaseFrame

namespace Program.BackstopReleaseTransition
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
open BackstopReleaseRoute (Slots slots)
open BackstopReleasePair (first second allowance retire returned capOut posOut)
open BackstopReleaseUpdate (fewer)
open LaneEndFrame (At)
open LaneEndWire (set writeMargin writePos writeBudget)
open LaneEndFunding (credited drained Funded)
open LaneEndSerialize (emptyCash)
open LaneEndCarry (result)
open LaneEndCredit (Ledger pay)
open OwnerDual (Both)
open CollectSequence (bind)
variable {q : Slots} {ma ca ip bu : Raw} {paid : Ledger}
open BackstopReleaseFrame (Layout Data Outside Effect Revised close preserve update)

def transition (q : Slots) : SolanaM Unit := do
  LaneEndPrincipal.move (dataPtr q.m) (dataPtr q.p)
  close q

abbrev After (s : SvmState) (q : Slots) (f : Fixed) (z : Extra) :=
  Data s q f (credited f.margin.raw (state f z).money) f.capacity.raw
    (drained f.position.raw) f.budget.raw

abbrev Changed (s t : SvmState) (q : Slots) (f : Fixed) (y : State) :=
  Effect s t q f (writeMargin f.margin.raw y) (writeCap f.capacity.raw y)
    (writePos f.position.raw y) (writeBudget f.budget.raw y)

theorem clear : LaneEndRule.withdrawable (state f z) false = true := by
  simp [LaneEndRule.withdrawable,LaneEndRule.flat,state]

variable (loc : Layout q f)
include loc

theorem check (v : Nat) (z : Extra) :
    Revised f (set f.margin.raw 83 8 v) (emptyCash f.position.raw) ↔
      room (state f z) false = true := by
  have m := loc.ms
  unfold Revised LaneEndCounter.fits
  rw [LaneEndSerialize.generation loc.ps,LaneEndField.same (by omega) (.inr (by decide)),
    LaneEndField.same (by omega) (.inr (by decide))]
  simp [room,state]
  grind

theorem parent (v : Nat) : fewer (set f.margin.raw 83 8 v) =
    set (set (set f.margin.raw 83 8 v) 99 2 (read f.margin.raw.data 99 2-1))
      101 8 (read f.margin.raw.data 101 8+1) := by
  have m := loc.ms
  unfold fewer
  rw [LaneEndField.same (by omega) (.inr (by decide)),LaneEndField.same (by omega) (.inr (by decide))]

theorem child (z : Extra) (paid : Ledger) :
    posOut (emptyCash f.position.raw) = writePos f.position.raw (result (state f z) false paid) := by
  rw [posOut,LaneEndSerialize.generation loc.ps,LaneEndSerialize.positionOrder loc.ps]
  rfl

theorem receipt (start : After s q f z) (fund : Funded f.margin.raw f.position.raw (state f z).money paid) :
    (settle (state f z) false = some (result (state f z) false paid) ∧
      ∃ t, transition q s = .ok () t ∧ Changed s t q f (result (state f z) false paid)) ∨
    (settle (state f z) false = none ∧ ∃ e t, transition q s = .err e t ∧ traceOf t = traceOf s) := by
  have a := loc.before
  have b := loc.cap
  have c := loc.middle
  have d := loc.pos
  have e := loc.after
  have m := loc.ms
  have p := start.position.size
  have ml := start.margin.size
  have same := OwnerDual.start start.margin.image start.position.image (by omega)
  unfold transition
  rcases LaneEndPrincipal.receipt same ml p with ⟨yes,u,ok,out⟩|⟨no,err⟩
  · rw [LaneEndFunding.totalCash fund,credited,LaneEndReorder.replace _ _ (by omega)] at out
    have lm : (set f.margin.raw 83 8 (LaneEndMoney.changed (state f z).money paid).root).data.length =
        1698 := (LaneEndField.len (by omega)).trans m
    have lp : (emptyCash f.position.raw).data.length = 157 :=
      (LaneEndField.len (a:=drained f.position.raw) (by omega)).trans p
    have pl : (set (drained f.position.raw) 45 8 0).data.length = 157 := lp
    have mid : Data u q f (set f.margin.raw 83 8 (LaneEndMoney.changed (state f z).money paid).root)
        f.capacity.raw (emptyCash f.position.raw) f.budget.raw :=
      ⟨⟨out.left,lm⟩,preserve start.capacity out (by omega),⟨out.right,lp⟩,preserve start.budget out (by omega)⟩
    rw [bind ok]
    rcases update loc mid with ⟨good,w,done,moved⟩|⟨bad,w,fail,tr⟩
    · rw [parent loc,child loc z paid] at moved
      refine .inl ⟨LaneEndRule.decision.mpr ⟨clear,(check loc _ z).mp good,_,
        (LaneEndFunding.admitted fund).mp yes,rfl⟩,w,done,
        ⟨moved.toData,?_,moved.quiet.trans out.quiet⟩⟩
      intro j h
      rw [moved.unchanged _ h,out.frame _ (by rw [lm];exact h.1) (by rw [pl];exact h.2.2.1)]
    · have neg := mt (check loc _ z).mpr bad
      exact .inr ⟨LaneEndRule.refused.mpr (.inr (.inr (by simpa using neg))),_,w,fail,tr.trans out.quiet⟩
  · exact .inr ⟨LaneEndRule.refused.mpr (.inr (.inl ((LaneEndFunding.denied fund).mp no))),
      _,s,LaneEndCounter.fail err _,rfl⟩

omit loc in
theorem silent : CollectLogLevel.Stable (transition q) := by
  unfold transition LaneEndPrincipal.move close BackstopRelease.close Owner.move Owner.bump
  repeat' first
    | exact LaneEndLevel.guardLevel _ _
    | (refine CollectLogLevel.bind ?_ ?_)
    | (intro s x t h; cases h; rfl)
    | (split)
    | intro _

end Program.BackstopReleaseTransition
