import PlacementCrossVisit

namespace Program.PlacementCrossPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSerialized (slot)
open CollectRows (Book)
open PlacementCrossFrame (State Frame)
open Portfolio (Row)
open PlacementCrossSnapshot (Quote Mapped marks)
open PlacementCrossPosition (cost)
open PlacementCrossFlag (blocked)
open PlacementCrossVisit (Allowed Result ordinal)
open PlacementPreview (sound)

/-- Rows enter the reference totals in margin order. An absent target
(the sentinel 16) leaves all existing rows in the sibling set. -/
def rows (b : Book) (target : Ptr) (n : Nat) : List Row :=
  (List.range n).filterMap (fun i => if target = ordinal i then none else CollectRows.load b i)

def used (b : Book) (target : Ptr) : Nat → List Key
  | 0 => []
  | i+1 => if target = ordinal i then used b target i else marks b i (used b target i)

def flag (b : Book) (target : Ptr) : Nat → Bool
  | 0 => false
  | i+1 => if target = ordinal i then flag b target i else
      flag b target i || (RiskWire.lookup b.xs (b.keys i).risk).any (fun risk => blocked b.m risk i)

def spent (b : Book) (target : Ptr) : Nat → Nat
  | 0 => 0
  | i+1 => spent b target i + (if target = ordinal i then cost b i else 192+cost b i)

def Ready (b : Book) (target : Ptr) (n : Nat) := ∀ i < n, Allowed b target i

structure Built (b : Book) (target : Ptr) (base : SvmState) (n : Nat) (s : SvmState) : Prop where
  ready : Ready b target n
  current : State b s (used b target n) (rows b target n) (flag b target n)
  frame : Frame b base s (spent b target n)
  valid : ∀ x ∈ rows b target n, sound x = true

variable {b : Book} {base s t : SvmState} {target : Ptr} {n i j : Nat}

theorem bound (b : Book) (target : Ptr) (i : Nat) : spent b target i ≤ 240*i := by
  induction i with
  | zero => simp [spent]
  | succ i ih =>
    have small : cost b i ≤ 48 := by unfold cost;split <;> decide
    rw [spent]
    split <;> omega

theorem shorter (le : i ≤ j) (h : Ready b target j) : Ready b target i :=
  fun k lt => h k (Nat.lt_of_lt_of_le lt le)

theorem extend (old : Ready b target i) (last : Allowed b target i) : Ready b target (i+1) := by
  intro k lt
  by_cases eq : k = i
  · exact eq.symm ▸ last
  · exact old _ (by omega)

theorem length (b : Book) (target : Ptr) (i : Nat) : (rows b target i).length ≤ i := by
  unfold rows
  exact Nat.le_trans (List.length_filterMap_le _ _) (Nat.le_of_eq List.length_range)

theorem append (before : Built b target base i s) (ok : Allowed b target i)
    (out : Result b target i s (used b target i) (rows b target i) (flag b target i) t) :
    Built b target base (i+1) t := by
  have next := extend before.ready ok
  by_cases sel : target = ordinal i
  · rw [Result,ite_eq_left sel] at out
    have eq : rows b target (i+1) = rows b target i := by
      simp [rows,List.range_succ,sel]
    refine ⟨next,?_,?_,?_⟩
    · rw [used,flag,ite_eq_left sel,ite_eq_left sel,eq];exact out.1
    · rw [spent,ite_eq_left sel];exact before.frame.follow out.2
    · rw [eq];exact before.valid
  · rw [Result,ite_eq_right sel] at out
    obtain ⟨risk,quote,post,fr⟩ := out
    have eq : rows b target (i+1) = rows b target i ++ [CollectRates.row b.m risk i] := by
      simp [rows,List.range_succ,sel,quote.selected]
    refine ⟨next,?_,?_,?_⟩
    · rw [used,flag,ite_eq_right sel,ite_eq_right sel,eq,quote.hit]
      exact post
    · rw [spent,ite_eq_right sel];exact before.frame.follow fr
    · intro x mem
      rw [eq,List.mem_append,List.mem_singleton] at mem
      rcases mem with old | rfl
      · exact before.valid x old
      · exact PlacementCrossPosition.sound quote ok.2.1

structure Initial (b : Book) (target : Ptr) (base : SvmState) (n : Nat) : Prop where
  site : CollectSite.Site base b.ctx b.p b.e b.c b.m b.xs []
  zero : base.readU64 (b.ctx+16) = 0
  cap : n ≤ 16
  high : b.ctx.toNat+256 ≤ 0x400000000
  space : 240*n ≤ base.stackSp.toNat
  mapping : ∀ i < n, target ≠ ordinal i → ∀ s, Built b target base i s → Mapped b s i

theorem start (h : Initial b target base n) :
    ∃ s, PlacementTotals.start (b.ctx+160) base = .ok () s ∧ Built b target base 0 s := by
  have hi := h.high
  have p := PlacementCrossFrame.pos hi
  obtain ⟨s,op,fr,out⟩ := PlacementAppend.reset base
    (show PlacementArea.Space (b.ctx+160) by unfold PlacementArea.Space;omega)
  obtain ⟨post,frame⟩ := PlacementCrossFrame.update h.site hi fr
    (show (base.readU64 (b.ctx+16) != 0) = false by simp [h.zero]) out
  exact ⟨s,op,fun i lt => by omega,post,frame,by simp [rows]⟩

theorem step (h : Initial b target base n) (cap : i < n) (before : Built b target base i s) :
    FundSpec.Spec s (PlacementMarkets.visit b.ctx b.p target (ordinal i))
      (Ready b target (i+1)) (Built b target base (i+1)) := by
  have := h.cap
  have := h.space
  have := before.frame.level
  have := bound b target i
  have := length b target i
  have op := PlacementCrossVisit.checked before.current h.high (by omega) before.valid
    (by omega) (show i < 16 by omega) (fun ne => h.mapping i cap ne s before)
  exact op.map ⟨fun next => next i (by omega),extend before.ready⟩ (fun _ => append before)

end Program.PlacementCrossPrefix
