import MakerQuotePotential

namespace Program.MakerQuoteDelta
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteSkew (change)
open MakerQuoteWord (word)
variable {x u tick : Ptr} {s : SvmState}

theorem scaled (d u tick : Ptr) : d/u*tick =
    word ((tick.toNat : Int) * (d.toNat/u.toNat : Nat)) := by
  rw [Int.mul_comm,← MakerQuoteWord.mul,← UInt64.toNat_div,
    MakerQuoteWord.unsigned,MakerQuoteWord.unsigned]

theorem run (pos : 0 < u.toNat) (x tick : Ptr) (s : SvmState) :
    MakerQuoteMath.marginal x u tick s = .ok
      (word ((tick.toNat : Int)*change u.toNat ((x.toNat : Int)-200000000))) s := by
  have nonzero : (u != 0) = true := by
    rw [bne_iff_ne];intro he;rw [he,show (0:Ptr).toNat = 0 by rfl] at pos;omega
  have fixed : (200000000:Ptr).toNat = 200000000 := rfl
  have prev : (199999999:Ptr).toNat = 199999999 := rfl
  rw [MakerQuoteMath.marginal,nonzero,MakerClock.bind (show
    SolanaM.require true 6004 s = .ok () s by rfl)]
  split
  · next ge =>
    have low : 200000000 ≤ x.toNat := UInt64.le_iff_toNat_le.mp ge
    rw [scaled,UInt64.toNat_sub_of_le _ _ ge,fixed,change,ite_eq_left (by omega),
      show ((x.toNat:Int)-200000000).toNat = x.toNat-200000000 by omega]
    rfl
  · next lt =>
    rw [ge_iff_le,UInt64.le_iff_toNat_le,fixed] at lt
    have le : x ≤ 199999999 := UInt64.le_iff_toNat_le.mpr (by rw [prev];omega)
    rw [scaled,UInt64.toNat_sub_of_le _ _ le,prev,change,ite_eq_right (by omega),
      show (-((x.toNat:Int)-200000000)-1).toNat = 199999999-x.toNat by omega,
      Int.mul_neg,← Int.zero_sub,← MakerQuoteWord.sub]
    rfl

theorem small {step : Nat} {z : Int} (lo : -200000000 ≤ z) (hi : z ≤ 300000000) :
    -200000000 ≤ change step z ∧ change step z ≤ 300000000 := by
  unfold change
  split
  · have h := Nat.div_le_self z.toNat step
    have := Int.natCast_nonneg (z.toNat/step)
    omega
  · have h := Nat.div_le_self (-z-1).toNat step
    have := Int.natCast_nonneg ((-z-1).toNat/step)
    omega

theorem impact {tick step : Nat} {z : Int} (bound : tick ≤ 1000)
    (lo : -200000000 ≤ z) (hi : z ≤ 300000000) :
    -200000000000 ≤ (tick : Int)*change step z ∧
      (tick : Int)*change step z ≤ 300000000000 := by
  obtain ⟨lower,upper⟩ := small (step := step) lo hi
  have a := Int.mul_le_mul_of_nonneg_left lower (Int.natCast_nonneg tick)
  have b := Int.mul_le_mul_of_nonneg_left upper (Int.natCast_nonneg tick)
  omega

end Program.MakerQuoteDelta
