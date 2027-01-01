import ReceiptMaterialEventInput

namespace Program.ReceiptMaterialEventPair
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open ReceiptMaterialRule
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open FundBuffer (Prefix)
open SweepFeesBuffer (constant)
open FlatDefaultEventEnd (pair)
variable {s t u : SvmState} {p : Ptr}

theorem wide {k i n : Nat} {xs : Bytes} (h : Prefix k s t p xs i) (arg : Pair) (eq : val arg = n)
    (space : 16+i+16 ≤ k := by decide) :
    ∃ a u, storeU64 (p+16) (UInt64.ofNat i) arg.lo t = .ok () a ∧
      storeU64 (p+16) (UInt64.ofNat (i+8)) arg.hi a = .ok () u ∧
      Prefix k s u p (xs++encode 16 n) (i+16) := by
  obtain ⟨a,lo,left⟩ := constant h arg.lo (by omega)
  obtain ⟨u,hi,right⟩ := constant left arg.hi (by omega)
  unfold val at eq
  rw [List.append_assoc _ (encode 8 arg.lo.toNat),pair,eq] at right
  exact ⟨a,u,lo,hi,right⟩

end Program.ReceiptMaterialEventPair
