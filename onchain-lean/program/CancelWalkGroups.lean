import CancelWalkPrefix
import CollectBlock

namespace Program.CancelWalkGroups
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
open CancelWalkPrefix (Ready Built Initial shorter)
open CancelKeeperWalk (visit group)
variable {base : SvmState} {amount count : Ptr}

/-- A partially occupied group stops at its first unused ordinal.
The index is global across all four groups. -/
def block (b : Book) (count : Ptr) (i : Nat) : Nat → SolanaM Unit
  | 0 => pure ()
  | k+1 => if count ≤ ordinal i then pure () else do
    visit b.ctx b.p (ordinal i)
    block b count (i+1) k

theorem four (b : Book) (count : Ptr) (i : Nat) :
    group b.ctx b.p count (ordinal i) = block b count i 4 := by
  simp only [group,block,ordinal,CollectGroup.unit,UInt64.ofNat_add,show UInt64.ofNat 1 = 1 by rfl,
    UInt64.add_assoc,show (1:Ptr)+1 = 2 by rfl,show (2:Ptr)+1 = 3 by rfl]
  rfl

theorem idle (init : Built b base cash i s) :
    FundSpec.Spec s (pure ()) (Ready b i) (Built b base cash i) := by
  refine ⟨fun _ => ⟨s,rfl⟩,?_⟩
  intro t op
  change SvmStep.ok () s = .ok () t at op
  cases op
  exact ⟨init.ready,init⟩

theorem segment (h : Initial b base count.toNat)
    (limit : i+k ≤ 16) (init : Built b base cash (min count.toNat i) s) :
    FundSpec.Spec s (block b count i k)
      (Ready b (min count.toNat (i+k))) (Built b base cash (min count.toNat (i+k))) := by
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
      have a := CancelWalkPrefix.step h (show i < count.toNat by omega) init
      have follow (u : SvmState) (built : Built b base cash (i+1) u) :=
        ih (i := i+1) (s := u) (by omega)
          (by rwa [show min count.toNat (i+1) = i+1 by omega])
      exact CollectBlock.join a follow (shorter (by omega))

theorem batch (h : Initial b base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b base cash (min count.toNat i) s) :
    FundSpec.Spec s (group b.ctx b.p count (ordinal i))
      (Ready b (min count.toNat (i+4))) (Built b base cash (min count.toNat (i+4))) := by
  rw [four];exact segment h cap init

theorem extend {next : SolanaM Unit} (h : Initial b base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b base cash (min count.toNat i) s)
    (tail : ∀ u, Built b base cash (min count.toNat (i+4)) u →
      FundSpec.Spec u next (Ready b (min count.toNat 16))
        (Built b base cash (min count.toNat 16))) :
    FundSpec.Spec s (do group b.ctx b.p count (ordinal i);next)
      (Ready b (min count.toNat 16)) (Built b base cash (min count.toNat 16)) :=
  CollectBlock.join (batch h cap init) tail (shorter (by omega))

def walk (ctx ma amount count : Ptr) : SolanaM Unit := do
  storeU64 ctx 80 0
  CancelKeeperTotals.start (ctx+160) amount
  group ctx ma count 0
  group ctx ma count 4
  group ctx ma count 8
  group ctx ma count 12

theorem checked (h : Initial b base count.toNat) :
    FundSpec.Spec base (walk b.ctx b.p amount count)
      (Ready b count.toNat) (Built b base amount.toNat count.toNat) := by
  obtain ⟨s,op,init⟩ := CancelWalkPrefix.start h amount
  have start : Built b base amount.toNat (min count.toNat 0) s := by simpa using init
  have all : FundSpec.Spec base (walk b.ctx b.p amount count)
      (Ready b (min count.toNat 16)) (Built b base amount.toNat (min count.toNat 16)) := by
    unfold walk
    rw [← GovernRole.assoc]
    apply FundSpec.skip op
    apply extend (i:=0) h (by decide) start
    intro t one
    apply extend (i:=4) h (by decide) one
    intro u two
    apply extend (i:=8) h (by decide) two
    intro v three
    exact batch (i:=12) h (by decide) three
  rwa [Nat.min_eq_left h.cap] at all


end Program.CancelWalkGroups
