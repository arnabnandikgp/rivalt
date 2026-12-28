import CollectBlock

namespace Program.CollectPass
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance
open CollectPath
open CollectSequence
open CollectState
open CollectRiskFind CollectSerialized CollectPortfolio
open CollectSite Portfolio WideMemory
open WideDivide (pack)
open CollectProgress
open CollectSlot
open CollectGroup
open CollectRows
open CollectPrefix

/-! Compose the four groups in the exact order used by cross. The
zero count and partially occupied final group use the same proof. -/
def plan (ctx p count : Ptr) : SolanaM Unit := do
  let first := p+154
  let row := ctx+160
  Collect.plan4 ctx first row count 0
  Collect.plan4 ctx (first+384) (row+320) count 4
  Collect.plan4 ctx (first+768) (row+640) count 8
  Collect.plan4 ctx (first+1152) (row+960) count 12

def group (b : Book) (count : Ptr) (i : Nat) :=
  Collect.plan4 b.ctx (slot b.p i) (cell b i) count (UInt64.ofNat i)

theorem parts (b : Book) (count : Ptr) :
    plan b.ctx b.p count = (do
      group b count 0
      group b count 4
      group b count 8
      group b count 12 : SolanaM Unit) := by
  simp only [plan,group,cell,slot,UInt64.add_assoc]
  rfl

variable {b : Book} {s t y : SvmState} {i j k n : Nat} {rows : List Row}
    {x : Row} {used : List Key}
variable {base : SvmState} {count : Ptr}

theorem batch (h : Initial b base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b base (min count.toNat i) s) :
    FundSpec.Spec s (group b count i) (Ready b (min count.toNat (i+4)))
      (Built b base (min count.toNat (i+4))) := by
  rw [group,CollectGroup.four _ _ _ _ _ (by omega)]
  exact CollectBlock.segment h cap init

theorem extend {k : Nat} {next : SolanaM Unit} (h : Initial b base count.toNat)
    (cap : i+4 ≤ 16) (init : Built b base (min count.toNat i) s)
    (le : i+4 ≤ k)
    (tail : ∀ u, Built b base (min count.toNat (i+4)) u →
      FundSpec.Spec u next (Ready b (min count.toNat k)) (Built b base (min count.toNat k))) :
    FundSpec.Spec s (do group b count i;next)
      (Ready b (min count.toNat k)) (Built b base (min count.toNat k)) :=
  CollectBlock.join (batch h cap init) tail (CollectOrder.monotone (by omega))

theorem checked (h : Initial b base count.toNat) :
    FundSpec.Spec base (plan b.ctx b.p count) (Ready b count.toNat) (Built b base count.toNat) := by
  have start : Built b base (min count.toNat 0) base := by simpa using initial h
  have all : FundSpec.Spec base (plan b.ctx b.p count) (Ready b (min count.toNat 16))
      (Built b base (min count.toNat 16)) := by
    rw [parts]
    apply extend h (by decide) start (by decide)
    intro t first
    apply extend h (by decide) first (by decide)
    intro u second
    apply extend h (by decide) second (by decide)
    intro v third
    exact batch h (by decide) third
  rwa [Nat.min_eq_left h.cap] at all

end Program.CollectPass
