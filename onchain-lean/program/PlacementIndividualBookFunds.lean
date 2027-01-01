import PlacementIndividualBookResult
import PlacementIndividualOutputFunds

namespace Program.PlacementIndividualBookFunds
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open PlacementMarketMove (slot)
open PlacementIndividualBook (Input)
open PlacementIndividualBookDecision (Fits Space Admitted)
open PlacementIndividualBookFrame (Result)
open PlacementIndividualOutputFunds (Funded)
open PlacementPostingPrice (fee)
open IndividualRead (terms)
open RestingBalance (held)
open PlaceBinding (generation)
open CrossApproval (revision)

variable {s t : SvmState} {m r prior risk total : Ptr} {done : Bool}
    {i : Nat} {ma rec old : Raw} {raw msg : Bytes}

def opening (old : Raw) := byte old (terms old+56) == 0

def previous (old : Raw) := if opening old then 0 else held old (terms old)

theorem retained (h : IndividualPrior.Prior old (revision msg) (generation msg)
    (word ma 91) prior.toNat) :
    prior.toNat + previous old = (word ma 91).toNat ∧
      (word ma 91-prior).toNat = previous old := by
  have eq : prior.toNat + previous old = (word ma 91).toNat := by
    rcases h with ⟨fresh,eq⟩ | ⟨live,eq⟩
    · unfold IndividualPrior.Prepared at fresh
      simp only [previous,opening,fresh,beq_self_eq_true,ite_true,Nat.add_zero,eq]
    · have active := live.2.2.1.1
      rw [previous,opening,active,ite_eq_right (by decide)]
      exact eq
  exact ⟨eq,by rw [u64_sub_toNat_noWrap (by omega)];omega⟩

variable (priorOk : IndividualPrior.Prior old (revision msg) (generation msg)
    (word ma 91) prior.toNat) (charge : Funded msg prior risk total)
include priorOk charge

/-- The order's old hold must be covered by this slot. A coherent
input slot cannot overflow when replacing it with a funded hold. -/
theorem fits (lo : previous old ≤ Wire.read raw 84 8)
    (hi : Wire.read raw 84 8 ≤ (word ma 91).toNat) :
    Fits raw (word ma 91-prior) (total-prior) := by
  obtain ⟨sum,amount⟩ := retained priorOk
  have funded := charge.sum
  have cap := total.toNat_lt
  rw [Fits,amount,u64_sub_toNat_noWrap (by omega)]
  omega

/-- The new slot leaves every other market's aggregate unchanged.
Reservations of other orders in this same market are retained too. -/
theorem balance (out : Result s t m r i ma rec raw (word ma 91-prior)
    (total-prior) total (opening old) done) :
    let after := (t.readU64 (slot m i+84)).toNat
    previous old ≤ Wire.read raw 84 8 ∧
    after = Wire.read raw 84 8 - previous old + risk.toNat + (fee msg).toNat ∧
    after + (word ma 91).toNat = Wire.read raw 84 8 + total.toNat ∧
    total.toNat - after = (word ma 91).toNat - Wire.read raw 84 8 := by
  obtain ⟨sum,amount⟩ := retained priorOk
  have funded := charge.sum
  have covers := out.allowed.1.1
  have eq := out.balance
  rw [u64_sub_toNat_noWrap (by omega : prior.toNat ≤ total.toNat)] at eq
  dsimp only
  omega

end Program.PlacementIndividualBookFunds
