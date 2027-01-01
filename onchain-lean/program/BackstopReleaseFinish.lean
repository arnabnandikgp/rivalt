import BackstopReleaseEvents

namespace Program.BackstopReleaseFinish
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
open BackstopReleaseTransition (transition After Changed)
open LaneEndMovementFields (record)
open FundBuffer (Source)
open LaneEndBudgetFields (marginPrefix)
open LaneEndRule (decision checked changed)
open BackstopReleaseEvents (Ready movement)
open LaneEndFinish (kept)

def emit (q : Slots) (amount : Ptr) : SolanaM Unit := do
  if amount > 0 then Owner.emit q.m q.p q.m amount 2
  BackstopExit.emit (dataPtr q.m) (dataPtr q.c) (keyPtr q.c)

def finalEvents (slot : Ptr) (f : Fixed) (x y : State) :=
  (if x.money.lane = 0 then [] else [LaneEndEvents.moved slot f.margin.raw f.position.raw x y]) ++
    [published f y]

variable (ok : settle (state f z) false = some y) (h : Ready s q f y)
include h

theorem exitAfter (frame : OwnerScratch.Below s t t.stackSp)
    (level : t.stackSp.toNat = s.stackSp.toNat ∨ t.stackSp.toNat+240 = s.stackSp.toNat) :
    ∃ u, BackstopExit.emit (dataPtr q.m) (dataPtr q.c) (keyPtr q.c) t = .ok () u ∧
      GovernEmit.Emits t u (published f y) := by
  have lower := h.room
  have full := h.afterM
  have low : t.stackSp.toNat ≤ s.stackSp.toNat := by omega
  exact BackstopExitEvent.logged (kept h.margin low frame) (by omega)
    (kept h.cap low frame) h.afterC (kept h.who low frame) (width ..) (by omega)

include ok in
theorem finish {n : Ptr} (amount : n.toNat = read f.position.raw.data 45 8) :
    ∃ u, emit q n s = .ok () u ∧
      traceOf u = traceOf (OwnerTriple.logged s
        (finalEvents s.slot f (state f z) y)) ∧
      OwnerScratch.Below s u u.stackSp := by
  let x := state f z
  have cash : n.toNat = x.money.lane := amount
  unfold emit
  by_cases nz : n > 0
  · have nonzero : x.money.lane ≠ 0 := by
      rw [← cash]
      exact Nat.ne_of_gt (UInt64.lt_iff_toNat_lt.mp nz)
    obtain ⟨t,sent,emit⟩ := OwnerEmit.emitted (movement ok h)
    change Owner.emit q.m q.p q.m (UInt64.ofNat x.money.lane) 2 s = _ at sent
    rw [← cash,UInt64.ofNat_toNat] at sent
    have depth := LaneEndLevel.movement sent
    have room := h.room
    have level : t.stackSp.toNat+240 = s.stackSp.toNat := by
      rw [depth,u64_sub_toNat_noWrap (by change 240 ≤ _;omega),show (240:Ptr).toNat = 240 by rfl]
      omega
    obtain ⟨u,done,log⟩ := exitAfter h ⟨rfl,emit.keep⟩ (.inr level)
    refine ⟨u,?_,?_,rfl,fun q hi => (log.keep q (by omega)).trans (emit.keep q hi)⟩
    · rw [ite_eq_left nz,MakerClock.bind sent]
      exact done
    · change traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot f x y))
      rw [log.trace,OwnerEmit.loggedTrace _ emit.trace,finalEvents,ite_eq_right nonzero]
      simp only [OwnerTriple.logged,List.map_append,List.append_assoc]
      rfl
  · have zero : x.money.lane = 0 := by
      rw [← cash]
      change ¬ (0:UInt64) < n at nz
      rw [UInt64.lt_iff_toNat_lt,UInt64.toNat_zero] at nz
      omega
    obtain ⟨u,done,log⟩ := exitAfter h (t:=s) ⟨rfl,fun _ _ => rfl⟩ (.inl rfl)
    refine ⟨u,?_,?_,rfl,log.keep⟩
    · rw [ite_eq_right nz]
      exact done
    · change traceOf u = traceOf (OwnerTriple.logged s (finalEvents s.slot f x y))
      rw [finalEvents,ite_eq_left zero]
      exact log.trace



end Program.BackstopReleaseFinish
