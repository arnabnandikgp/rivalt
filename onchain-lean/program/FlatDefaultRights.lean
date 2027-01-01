import FlatDefaultFunds

namespace Program.FlatDefaultRights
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
open FlatDefaultData (Width)
open FlatDefaultBudget (charges residues)
open LaneEndSigns (wordNat)
variable {a d : Bytes} {i k j m x y : Nat}

open FlatDefaultFunds (Balances)
open FlatDefaultRead (Journal)
variable {z : Bundle}

def obligation (b : Bundle) := trading b + funding b
def reserved (b : Bundle) : Int := (available b : Int) + prior b
def external (b : Bundle) : Int :=
  ((Wire.read b.j.raw.data 148 16 : Int) - Wire.read b.j.raw.data 164 16) * scale -
    Wire.read b.j.raw.data 180 16

structure Conserved (b z : Bundle) : Prop where
  journal : Journal b z
  money : Balances b z
  writeoff : obligation z - obligation b = face b
  movement : reserved z - reserved b = (net b : Int)*scale
  reconcile : obligation z - obligation b - (reserved z - reserved b) +
    (external z - external b) = 0
  dust : prior z < scale
  limit : old z ≤ FlatDefaultRule.limit b
  allocation : funded z + allocated z = funded b + allocated b
  tokens : source z + custody z = source b + custody b
  reserve : funded z ≤ source z ∧ source z - funded z = source b - funded b
  clearing : allocated z ≤ custody z ∧ custody z - allocated z = custody b - allocated b
  bounded : available z + prior z ≤ custody z * scale ∧ available z + prior z ≤ cap * scale

theorem claims (j : Journal b z) (g : Balances b z) (acc : accounting b) :
    obligation z - obligation b = face b ∧ reserved z - reserved b = (net b : Int)*scale ∧
      external z - external b = (net b : Int)*scale - face b := by
  obtain ⟨one,rmax,_,dust,_⟩ := residues acc
  refine ⟨?_,?_,?_⟩
  · have debt : 0 < (-(trading b + funding b)).toNat := acc.1
    rw [obligation,obligation,g.entries.1,g.entries.2,face]
    omega
  · rw [reserved,reserved,g.pooled,j.pending]
    unfold scale at *
    omega
  · rw [external,external,j.paid,j.returned,j.applied]
    unfold net scale
    omega

theorem coverage (j : Journal b z) (g : Balances b z) (acc : accounting b) :
    available z + prior z ≤ custody z * scale ∧ available z + prior z ≤ cap * scale := by
  have bound := acc.2.2.2.2.2.1
  have max := acc.2.2.2.2.2.2.1
  have balance := (residues acc).2.2.2.1
  have debit := (residues acc).2.2.2.2
  rw [g.pooled,j.pending,g.vault]
  unfold scale at *
  omega

theorem conserved (w : Width b) (acc : accounting b) (ok : room b) (fit : counters b) :
    Conserved b (result b) := by
  have j := FlatDefaultRead.journal w acc ok
  have g := FlatDefaultFunds.balances w acc ok fit
  obtain ⟨debt,movement,external⟩ := claims j g acc
  have bound := residues acc
  have covered := acc.2.2.2.1.2.2.1
  have debit := Nat.le_trans bound.2.2.2.2 acc.2.2.2.1.1
  have active := acc.2.1.2.2.2
  refine ⟨j,g,debt,movement,by rw [debt,movement,external];omega,
    by rw [j.pending];exact bound.2.2.1,by rw [j.charge];exact acc.2.2.2.1.2.2.2.2.2.2,
    ?_,?_,?_,?_,coverage j g acc⟩
  · rw [g.fund,g.allocations];omega
  · rw [g.source,g.vault];omega
  · rw [g.fund,g.source];omega
  · rw [g.allocations,g.vault];omega

end Program.FlatDefaultRights
