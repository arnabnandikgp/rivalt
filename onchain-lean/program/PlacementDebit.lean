import PlacementClaim

namespace Program.PlacementDebit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open CollectSequence (bind)
open PlacementTotals (loss deduct)
variable {s : SvmState} {p a : Ptr} {z : Int}

theorem signed (amount : value s a = pack z) (cap : z.natAbs < 2^127) :
    Wide.sign a s = .ok (decide (z < 0)) s := by
  apply CollectCredits.neg
  rw [amount,FundSigned.representable _ cap]

theorem take (s : SvmState) (fit : Fits p) (a : Ptr) :
    WideOperation.Writes s (deduct p a) p (value s p - value s a) := by
  rw [WideOperation.Writes,deduct,bind (WideOperation.less s p a)]
  by_cases lt : value s p < value s a
  · rw [ite_eq_left (decide_eq_true lt),Nat.sub_eq_zero_of_le (Nat.le_of_lt lt)]
    exact WideOperation.set s fit 0 0
  · rw [ite_eq_right (mt of_decide_eq_true lt)]
    obtain ⟨t,op,sub⟩ := WideOperation.sub s fit p a
    have := WideMemory.size s p
    rw [show (2^128 + value s p - value s a) % 2^128 = value s p - value s a by omega] at sub
    exact ⟨t,op,sub⟩

theorem add (fit : Fits p) (amount : value s a = pack z) (cap : z.natAbs < 2^127)
    (room : value s p + (-z).toNat < 2^128) :
    WideOperation.Writes s (loss p a) p (value s p + (-z).toNat) := by
  rw [WideOperation.Writes,loss,bind (signed amount cap)]
  by_cases owing : z < 0
  · rw [ite_eq_left (decide_eq_true owing)]
    obtain ⟨t,op,sub⟩ := WideOperation.sub s fit p a
    rw [amount] at sub
    have eq : (2^128 + value s p - pack z) % 2^128 = value s p + (-z).toNat := by
      unfold pack
      omega
    rw [eq] at sub
    exact ⟨t,op,sub⟩
  · rw [ite_eq_right (mt of_decide_eq_true owing),show (-z).toNat = 0 by omega,Nat.add_zero]
    exact ⟨s,rfl,rfl,fun _ _ => rfl,rfl,rfl⟩

end Program.PlacementDebit
