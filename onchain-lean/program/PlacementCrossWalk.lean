import PlacementCrossPrefix
import CollectBlock

namespace Program.PlacementCrossWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectRows (Book)
open PlacementCrossVisit (ordinal)
open PlacementCrossPrefix (Ready Built Initial shorter)
open PlacementMarkets (visit group)
variable {b : Book} {base s : SvmState} {target count : Ptr} {i k : Nat}

/-- A partially occupied group stops at its first unused ordinal.
The index is global across all four groups. -/
def block (b : Book) (target count : Ptr) (i : Nat) : Nat → SolanaM Unit
  | 0 => pure ()
  | k+1 => if count ≤ ordinal i then pure () else do
    visit b.ctx b.p target (ordinal i)
    block b target count (i+1) k

theorem four (b : Book) (target count : Ptr) (i : Nat) :
    group b.ctx b.p target count (ordinal i) = block b target count i 4 := by
  simp only [group,block,ordinal,CollectGroup.unit,UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,
    UInt64.add_assoc,show (1:Ptr)+1 = 2 by rfl,show (2:Ptr)+1 = 3 by rfl]
  rfl

theorem idle (init : Built b target base i s) :
    FundSpec.Spec s (pure ()) (Ready b target i) (Built b target base i) := by
  refine ⟨fun _ => ⟨s,rfl⟩,?_⟩
  intro t op
  change SvmStep.ok () s = .ok () t at op
  cases op
  exact ⟨init.ready,init⟩

theorem segment (h : Initial b target base count.toNat)
    (limit : i+k ≤ 16) (init : Built b target base (min count.toNat i) s) :
    FundSpec.Spec s (block b target count i k)
      (Ready b target (min count.toNat (i+k))) (Built b target base (min count.toNat (i+k))) := by
  induction k generalizing i s with
  | zero => exact idle init
  | succ k ih =>
    rw [block]
    have eq : (ordinal i).toNat = i := by rw [ordinal,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    split
    · rename_i stop
      rw [UInt64.le_iff_toNat_le,eq] at stop
      rw [show min count.toNat (i+(k+1)) = min count.toNat i by omega]
      exact idle init
    · rename_i more
      rw [UInt64.le_iff_toNat_le,eq] at more
      rw [show min count.toNat i = i by omega] at init
      rw [show i+(k+1) = i+1+k by omega]
      have a := PlacementCrossPrefix.step h (show i < count.toNat by omega) init
      have follow (u : SvmState) (built : Built b target base (i+1) u) :=
        ih (i := i+1) (s := u) (by omega)
          (by rwa [show min count.toNat (i+1) = i+1 by omega])
      exact CollectBlock.join a follow (shorter (by omega))

theorem batch (h : Initial b target base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b target base (min count.toNat i) s) :
    FundSpec.Spec s (group b.ctx b.p target count (ordinal i))
      (Ready b target (min count.toNat (i+4))) (Built b target base (min count.toNat (i+4))) := by
  rw [four];exact segment h cap init

theorem extend {next : SolanaM Unit} (h : Initial b target base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b target base (min count.toNat i) s)
    (tail : ∀ u, Built b target base (min count.toNat (i+4)) u →
      FundSpec.Spec u next (Ready b target (min count.toNat 16))
        (Built b target base (min count.toNat 16))) :
    FundSpec.Spec s (do group b.ctx b.p target count (ordinal i);next)
      (Ready b target (min count.toNat 16)) (Built b target base (min count.toNat 16)) :=
  CollectBlock.join (batch h cap init) tail (shorter (by omega))

def walk (ctx ma target count : Ptr) : SolanaM Unit := do
  PlacementTotals.start (ctx+160)
  group ctx ma target count 0
  group ctx ma target count 4
  group ctx ma target count 8
  group ctx ma target count 12

theorem checked (h : Initial b target base count.toNat) :
    FundSpec.Spec base (walk b.ctx b.p target count)
      (Ready b target count.toNat) (Built b target base count.toNat) := by
  obtain ⟨s,op,init⟩ := PlacementCrossPrefix.start h
  have start : Built b target base (min count.toNat 0) s := by simpa using init
  have all : FundSpec.Spec base (walk b.ctx b.p target count)
      (Ready b target (min count.toNat 16)) (Built b target base (min count.toNat 16)) := by
    unfold walk
    apply FundSpec.skip op
    apply extend (i:=0) h (by decide) start
    intro t one
    apply extend (i:=4) h (by decide) one
    intro u two
    apply extend (i:=8) h (by decide) two
    intro v three
    exact batch (i:=12) h (by decide) three
  rwa [Nat.min_eq_left h.cap] at all

end Program.PlacementCrossWalk
