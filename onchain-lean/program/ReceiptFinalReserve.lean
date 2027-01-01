import ReceiptFinalRule

namespace Program.ReceiptFinalReserve
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}

open ReceiptFinalHistorical

structure Allocation (b : Bundle) : Prop where
  cap : claims b.r + earmarked b.r ≤ ReceiptFinalHistorical.cap * scale
  valid : paid b.g ≤ claims b.r
  due : ReceiptFinalHistorical.due b.r b.g ≤ earmarked b.r
  assigned : debt b.g + ReceiptFinalHistorical.due b.r b.g = draw b.r * scale
  prior : ReceiptFinalRule.prior b < scale

theorem funds (a : eligible b) : Allocation b := by
  obtain ⟨⟨⟨_,_,_,_,_,_,draw,ceiling,back⟩,paid,debit,_⟩,prior,_,reserve⟩ := a
  have room : debt b.g ≤ ReceiptFinalHistorical.draw b.r * scale := by
    unfold scale at draw
    unfold scale
    omega
  exact ⟨Nat.le_trans back ceiling,paid,reserve,Nat.add_sub_of_le room,prior⟩

structure Claims (b : Bundle) : Prop where
  release : released b + paid b.g + due b.r b.g = claims b.r + earmarked b.r
  returned : refund b * scale + carry b = prior b + due b.r b.g
  bounded : released b ≤ cap * scale
  subatom : carry b < scale
  limit : refund b ≤ draw b.r
  gross : draw b.r ≤ cap
  headroom : refund b ≤ cap
  zero : draw b.r = 0 → debt b.g = 0 ∧ refund b = 0 ∧ carry b = prior b

theorem claimsChecked (a : eligible b) : Claims b := by
  obtain ⟨cost,paid,due,issued,history⟩ := funds a
  have d := a.1.1.2.2.2.2.2.2.2.1
  have drawn : draw b.r * scale ≤ cap * scale := by
    unfold total at d
    omega
  unfold cap scale at *
  constructor <;> simp only [released,refund,carry,cap,scale] <;> omega

theorem recognized (a : eligible b) :
    equity b.r = (paid b.g : Int) - debt b.g := by
  obtain ⟨⟨_,_,_,_,_,close,net⟩,_,empty,_⟩ := a
  omega

theorem exactDebt (a : eligible b) (one : exactDeficit b.r) : debt b.g = deficit b.r := by
  have eq := a.1.1.2.2.2.1.2.2.2.2.2
  have le := a.1.2.2.1
  have earned := (funds a).assigned
  have ok := (funds a).due
  rw [reserve,ite_eq_left one] at eq
  unfold scale at eq earned
  omega

theorem conserved (a : eligible b) :
    available b + released b + carry b + refund b * scale =
      available b + (claims b.r - paid b.g) + earmarked b.r + prior b := by
  have v := (claimsChecked a).release
  have t := (claimsChecked a).returned
  have := (funds a).valid
  omega

end Program.ReceiptFinalReserve
