import CancelWalkAdd

namespace Program.CancelWalkVisit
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

open CancelWalkAdd (record after)
open CancelKeeperWalk (visit)

def Allowed (b : Book) (i : Nat) := (∃ risk, Quote b i risk) ∧ valid b i

def Result (b : Book) (i : Nat) (s : SvmState) (keys : List Key) (cash : Nat)
    (xs : List Row) (bad : Bool) (t : SvmState) :=
  ∃ risk, Quote b i risk ∧ after b i (marks b i keys) cash xs bad risk t ∧ Effect b s t 240

theorem route (h : State b s keys cash xs bad) (cap : i < 16) :
    visit b.ctx b.p (ordinal i) s =
      (Collect.snapshot b.ctx (slot b.p i) >>= record b.ctx (slot b.p i) (ordinal i)) s := by
  rw [visit,bind (PlacementCrossVisit.address h.site cap)]
  rfl

theorem checked (h : State b s keys cash xs bad) (hi : b.ctx.toNat+256 ≤ 0x400000000)
    (space : 240 ≤ s.stackSp.toNat) (prior : ∀ x ∈ xs, sound x = true) (len : xs.length < 16)
    (cap : i < 16) (map : Mapped b s i) :
    FundSpec.Spec s (visit b.ctx b.p (ordinal i)) (Allowed b i)
      (Result b i s keys cash xs bad) := by
  have finish {a : Ptr} {v : SvmState} (op : Collect.snapshot b.ctx (slot b.p i) s = .ok a v) :
      FundSpec.Spec v (record b.ctx (slot b.p i) (ordinal i) a)
        (Allowed b i) (Result b i s keys cash xs bad) := by
    obtain ⟨risk,ok,loc⟩ := PlacementCrossSnapshot.committed h.site (by omega) map cap op
    obtain ⟨seen,fr⟩ := CancelWalkFrame.lookup h hi loc.effect loc.view
    have := loc.effect.level
    exact (CancelWalkAdd.checked seen hi (by omega) prior len cap ok loc.image loc.width loc.low).map
      ⟨fun x => x.2,fun leg => ⟨⟨_,ok⟩,leg⟩⟩ (fun _ _ post => ⟨_,ok,post.1,fr.follow post.2⟩)
  constructor
  · intro yes
    obtain ⟨risk,quote⟩ := yes.1
    obtain ⟨a,t,op⟩ := PlacementCrossSnapshot.complete h.site (by omega) map cap quote
    rw [route h cap,bind op]
    exact (finish op).complete yes
  · intro t op
    rw [route h cap,bind_ok_iff] at op
    obtain ⟨a,v,read,run⟩ := op
    exact (finish read).committed run

end Program.CancelWalkVisit
