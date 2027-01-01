import MakerQuoteCheck

namespace Program.MakerQuoteAmount
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerQuoteRule (Order base offsets cost potential inventory)
open MakerQuoteLot (origin)
open MakerQuoteSkew (total)
open MakerQuoteWord (word)
open MakerQuoteReady (Admitted start)
open MakerRegionInput (ptr)
variable {x : Bytes} {o : Order} {j : Nat} {s : SvmState} {p side anchor : Ptr}

def skew (x : Bytes) (o : Order) (j : Nat) :=
  total (Wire.read x 201 8) (origin x o + j).natAbs

def amount (side anchor lots prior next first last tick : Ptr) :=
  let adjust := next-prior+(last-first)*tick
  if side == 0 then anchor*lots+adjust else anchor*lots-adjust

theorem contribution (x : Bytes) (o : Order) :
    ((skew x o o.lots : Int)-skew x o 0)*(Wire.read x 209 8 : Int) =
    potential x (inventory o o.lots) - potential x o.inventory := by
  have zero : inventory o 0 = o.inventory := by simp [inventory]
  have old := MakerQuoteLot.atLot x o 0
  rw [zero] at old
  rw [MakerQuoteLot.atLot x o o.lots,old,Int.mul_comm,Int.mul_sub]
  rfl

theorem computed (x : Bytes) (which : side.toNat = o.side) (face : anchor.toNat = o.anchor) :
    amount side anchor (UInt64.ofNat o.lots)
      (UInt64.ofNat (offsets x (base o) o.consumed))
      (UInt64.ofNat (offsets x (base o) (o.consumed+o.lots)))
      (word (skew x o 0)) (word (skew x o o.lots)) (word (Wire.read x 209 8)) =
    word (cost x o o.lots) := by
  rw [← MakerQuoteWord.unsigned anchor,face]
  simp only [amount,MakerQuoteWord.nat,MakerQuoteWord.sub,MakerQuoteWord.mul,MakerQuoteWord.add,
    contribution,cost]
  simp only [beq_iff_eq,← UInt64.toNat_inj (a := side) (b := 0),which,show (0:Ptr).toNat = 0 by rfl]
  split <;> rfl

theorem guard (good : MakerQuoteRule.valid x o = true) :
    (UInt64.ofNat o.lots ≤ word (cost x o o.lots) &&
      word (cost x o o.lots) ≤ UInt64.ofNat o.lots * 1000000) = true ∧
    word (cost x o o.lots) = UInt64.ofNat (cost x o o.lots).toNat := by
  have h := (MakerQuoteReady.criteria.mp good).1
  have cap := MakerQuoteReady.room h
  have pos := h.positive
  have b := (MakerQuoteTotal.quote good).2
  have value := MakerQuoteWord.small (x := cost x o o.lots) (by omega) (by omega)
  have eq : word (cost x o o.lots) = UInt64.ofNat (cost x o o.lots).toNat := by
    rw [MakerQuoteWord.nat,Int.toNat_of_nonneg (by omega)]
  refine ⟨?_,eq⟩
  simp only [Bool.and_eq_true,decide_eq_true_eq,UInt64.le_iff_toNat_le,UInt64.toNat_mul,
    UInt64.toNat_ofNat',Nat.mod_eq_of_lt (show o.lots < 2^64 by omega),
    show (1000000:Ptr).toNat = 1000000 by rfl]
  omega

theorem unit (im : BytesAt s p x) (h : Admitted x o) (le : j ≤ o.lots) :
    MakerQuoteMath.potential (UInt64.ofNat (start x o+j)) (s.readU64 (ptr p 190+11)) s =
      .ok (word (skew x o j)) s := by
  have step := (MakerQuoteReady.reads h im).1
  obtain ⟨_,_,size,z⟩ := MakerQuoteReady.distance h le
  have bound : (UInt64.ofNat (start x o+j)).toNat = start x o+j := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have op := MakerQuotePotential.run (x := UInt64.ofNat (start x o+j))
    (u := s.readU64 (ptr p 190+11)) (by rw [bound];exact size)
    (by rw [step];exact h.shape.2.2.2.2.1.1) s
  rw [op,step,bound,z];rfl

end Program.MakerQuoteAmount
