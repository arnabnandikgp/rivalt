import FlatDefaultDebt
import FlatDefaultData
import SweepFeesEligible
import FlatDefaultLimits

namespace Program.FlatDefaultBudget
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open WideValue (join)
open LaneEndSigns (wordNat)
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high)
open SweepFeesMath (plus minus)
open SweepFeesEligible (load requireStep totalStep)
variable {amount : Ptr}

theorem charges (ok : budget b) :
    draw b ≤ cap ∧ gross b ≤ cap ∧ draw b ≤ source b := by
  exact ⟨Nat.le_trans ok.1 ok.2.1,Nat.le_trans ok.2.2.2.2.2.2 ok.2.2.2.1,Nat.le_trans ok.1 ok.2.2.1⟩

theorem residues (ok : accounting b) :
    1 ≤ draw b ∧ refund b ≤ 1 ∧ pending b < scale ∧
    face b + pending b = prior b + net b * scale ∧ net b ≤ draw b := by
  obtain ⟨debt,_,_,_,remain,_⟩ := ok
  unfold net pending refund owed draw scale at *
  omega

theorem nfit (ok : budget b) : (UInt64.ofNat (draw b)).toNat = draw b := by
  have amount := (charges ok).1
  unfold cap at amount
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt amount (by decide : 10^15 < 2^64))]

theorem rfit (ok : accounting b) : (UInt64.ofNat (refund b)).toNat = refund b := by
  have amount := (residues ok).2.1
  rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt amount (by decide : 1 < 2^64))]

theorem netFit (ok : accounting b) :
    (UInt64.ofNat (draw b) - UInt64.ofNat (refund b)).toNat = net b := by
  have n := nfit ok.2.2.2.1
  have r := rfit ok
  have := residues ok
  rw [minus (by rw [n,r];exact Nat.le_trans this.2.1 this.1),n,r]

def grossWord (b : Bundle) (n : Ptr) : Ptr :=
  (if word b.j.raw 116 == word b.risk.raw 197 then word b.j.raw 124 else 0) + n

theorem grossFit (ok : budget b) (size : amount.toNat = draw b) :
    (grossWord b amount).toNat = gross b := by
  have bound := (charges ok).2.1
  unfold cap at bound
  have g : (if word b.j.raw 116 == word b.risk.raw 197 then word b.j.raw 124 else (0:Ptr)).toNat =
      (if period b = epoch b then old b else 0) := by
    simp only [beq_iff_eq,← UInt64.toNat_inj,wordNat,period,epoch,old]
    split <;> first | rfl | exact wordNat ..
  rw [grossWord,plus (by rw [g,size];exact Nat.lt_of_le_of_lt bound (by decide)),g,size]


end Program.FlatDefaultBudget
