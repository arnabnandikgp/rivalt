import PlacementCost
import PlacementPersisted
import CollectCeiling

namespace Program.PlacementCostBound
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectCeiling (charge)
open PlacementCost (gap)
variable {s : SvmState} {p qty mark limit rate : Ptr} {buy : Bool}

def difference (m l : Nat) (buy : Bool) := if buy then l-m else m-l
def weighted (q m r : Nat) := q*m*r
def slippage (q m l : Nat) (b : Bool) := q*difference m l b
def amount (q m l r : Nat) (b : Bool) :=
  charge (weighted q m r) 10000000000 + charge (slippage q m l b) 1000000

theorem exactGap (mark limit : Ptr) (buy : Bool) :
    (gap mark limit buy).toNat = difference mark.toNat limit.toNat buy := by
  cases buy <;> simp only [gap,difference,ite_true,Bool.false_eq_true,ite_false,
    UInt64.lt_iff_toNat_lt]
  all_goals
    split
    · rw [PlacementFundedSlot.diff (by omega)]
    · rw [show (0:Ptr).toNat = 0 by rfl];omega

structure Bounds (q m l r : Nat) : Prop where
  qty : q ≤ 100000000
  mark : m ≤ 1000000000000000
  limit : l ≤ 1000000000000000
  rate : r ≤ 10000

theorem fit {q m l r : Nat} (ok : Bounds q m l r) (b : Bool) :
    weighted q m r < 2^128 ∧ amount q m l r b < 2^64 := by
  have bound : difference m l b ≤ 1000000000000000 := by
    have := ok.mark
    have := ok.limit
    unfold difference
    split <;> omega
  have loss : slippage q m l b ≤ 100000000*1000000000000000 := Nat.mul_le_mul ok.qty bound
  have im : weighted q m r ≤ 100000000*1000000000000000*10000 :=
    Nat.mul_le_mul (Nat.mul_le_mul ok.qty ok.mark) ok.rate
  unfold amount charge
  split <;> split <;> omega

theorem value {n : Nat} {d : Ptr} (pos : d.toNat > 0) (cap : d.toNat ≤ 10^12)
    (eq : WideMemory.value s p = n) (room : charge n d.toNat < 2^64) :
    Collect.ceiling p d s = .ok (UInt64.ofNat (charge n d.toNat)) s := by
  rw [CollectCeiling.read s p d pos cap,eq,CollectCeiling.answer,ite_eq_left room]

theorem result (scratch : WideMemory.Fits p)
    (ok : Bounds qty.toNat mark.toNat limit.toNat rate.toNat) (s : SvmState) (buy : Bool) :
    ∃ risk t, PlacementCost.cost p qty mark limit rate buy s = .ok risk t ∧
      risk.toNat = amount qty.toNat mark.toNat limit.toNat rate.toNat buy ∧
      WideMemory.Stored s t p (slippage qty.toNat mark.toNat limit.toNat buy) := by
  have ⟨fits,bound⟩ := fit ok buy
  unfold amount at bound
  unfold weighted at fits
  obtain ⟨u,write,first⟩ := WideOperation.product s scratch qty mark
  obtain ⟨v,scale,second⟩ := WideOperation.times u scratch p rate
  rw [first.eq,Nat.mod_eq_of_lt fits] at second
  have im := value (d := 10000000000) (by decide) (by decide) second.eq
    (by change charge (weighted qty.toNat mark.toNat rate.toNat) 10000000000 < _;omega)
  obtain ⟨t,subtract,last⟩ := WideOperation.product v scratch qty (gap mark limit buy)
  rw [exactGap] at last
  have loss := value (d := 1000000) (by decide) (by decide) last.eq
    (by change charge (slippage qty.toNat mark.toNat limit.toNat buy) 1000000 < _;omega)
  rw [PlacementCost.cost,CollectSequence.bind write,CollectSequence.bind scale,
    CollectSequence.bind im,CollectSequence.bind subtract,CollectSequence.bind loss]
  refine ⟨_,t,rfl,?_,(first.append second).append last⟩
  rw [← UInt64.ofNat_add,UInt64.toNat_ofNat']
  exact Nat.mod_eq_of_lt bound

end Program.PlacementCostBound
