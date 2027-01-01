import PlacementDebit

namespace Program.PlacementAdverse
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open WideMemory (Fits Apart value Stored)
open WideDivide (pack)
open CollectSequence (bind)
open PlacementTotals (adverse)
open Portfolio (Row quantum)
open PlacementCostModel (signed empty)
open PlacementCostBound (slippage)
variable {s : SvmState} {p a q m l : Ptr} {z : Int} {buy : Bool} {x : Row}

theorem amount (x : Row) (q m l : Nat) (buy : Bool) (price : (m : Int)*quantum = x.price) :
    (RestingPrice.delta x (signed q buy) ((l : Int)*quantum)).toNat =
      slippage q m l buy * 1000000 - (Rivalt.Risk.claim x.leg x.price x.index).toNat := by
  have move := PlacementCostModel.adverse 0 q m l 0 0 0 buy
  simp only [RestingPrice.delta,empty,Rivalt.Risk.claim,Int.zero_mul,
    Int.sub_zero,Int.add_zero] at move
  rw [price] at move
  unfold quantum at move
  dsimp only [RestingPrice.delta,quantum]
  omega

theorem paid (fit : Fits p) (room : Fits a) (sep : Apart p a)
    (balance : value s a = pack z) (cap : z.natAbs < 2^127)
    (bound : slippage q.toNat m.toNat l.toNat buy * 1000000 < 2^128) :
    WideOperation.Writes s (adverse p a q m l buy) p
      (slippage q.toNat m.toNat l.toNat buy * 1000000 - z.toNat) := by
  obtain ⟨u,mul,raw⟩ := WideOperation.product s fit q (PlacementCost.gap m l buy)
  rw [PlacementCostBound.exactGap] at raw
  obtain ⟨v,scale,ticks⟩ := WideOperation.times u fit p 1000000
  rw [raw.eq,show (1000000:Ptr).toNat = 1000000 by rfl] at ticks
  change Stored u v p ((slippage q.toNat m.toNat l.toNat buy * 1000000) % 2^128) at ticks
  rw [Nat.mod_eq_of_lt bound] at ticks
  have both := raw.append ticks
  have still := (both.other room sep).trans balance
  rw [WideOperation.Writes,adverse,bind mul,bind scale,bind (PlacementDebit.signed still cap)]
  by_cases owing : z < 0
  · rw [show z.toNat = 0 by omega,Nat.sub_zero,ite_eq_right (by simp [owing])]
    exact ⟨v,rfl,both⟩
  · rw [ite_eq_left (by simp [owing])]
    obtain ⟨t,op,out⟩ := PlacementDebit.take v fit a
    rw [ticks.eq,still,show pack z = z.toNat by unfold pack;omega] at out
    exact ⟨t,op,both.append out⟩

theorem run (fit : Fits p) (room : Fits a) (sep : Apart p a)
    (balance : value s a = pack (Rivalt.Risk.claim x.leg x.price x.index))
    (ok : PlacementPreview.sound x = true) (price : (m.toNat : Int)*quantum = x.price)
    (size : q.toNat ≤ 10^8) (limit : l.toNat ≤ 10^15) (buy : Bool) :
    WideOperation.Writes s (adverse p a q m l buy) p
      (RestingPrice.delta x (signed q.toNat buy) ((l.toNat : Int)*quantum)).toNat := by
  have rates := (PlacementPreview.soundIff.mp ok).2
  unfold CollectRow.Rates Portfolio.priceLimit at rates
  unfold quantum at price
  have diff : PlacementCostBound.difference m.toNat l.toNat buy ≤ 10^15 := by
    unfold PlacementCostBound.difference
    split <;> omega
  have mul := Nat.mul_le_mul size diff
  have cap := (PlacementMark.limits ok).1
  rw [amount x _ _ _ _ price]
  exact paid fit room sep balance (by omega) (by unfold slippage;omega)

end Program.PlacementAdverse
