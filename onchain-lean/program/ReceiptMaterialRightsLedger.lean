import ReceiptMaterialRightsMath

namespace Program.ReceiptMaterialRightsLedger
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptMaterialData (Width)
open ReceiptFinalHistorical
open FlatDefaultRead (block)
variable {b z : Bundle}

structure Ledger (b z : Bundle) : Prop where
  activeCash : atoms z.l 44 = atoms b.l 44 + whole b
  fees : atoms z.l 52 = atoms b.l 52
  settlement : atoms z.l 60 + whole b = atoms b.l 60
  sequence : atoms z.l 68 = atoms b.l 68 + 1
  same : allocated z = allocated b
  backed : ∀ vault : Nat, allocated z ≤ vault ↔ allocated b ≤ vault

theorem ledger (w : Width b) (room : released b) : Ledger b (result b) := by
  have sz := w.l
  obtain ⟨_,bound,available,_,_,_,_,step,_⟩ := room
  unfold allocated cap at bound
  have a := block b.l.raw.data 44 8 (atoms b.l 44 + whole b) (by omega) (by omega)
  have c := a.next 60 8 (atoms b.l 60 - whole b) (by omega) (by omega)
  have d := c.next 68 8 _ (by rw [a.length];omega) step
  have act : atoms (result b).l 44 = atoms b.l 44 + whole b :=
    (d.before 44 8).trans ((c.before 44 8).trans a.here)
  have fee : atoms (result b).l 52 = atoms b.l 52 :=
    (d.before 52 8).trans ((c.before 52 8).trans (a.after 52 8))
  have settlement : atoms (result b).l 60 = atoms b.l 60 - whole b :=
    (d.before 60 8).trans c.here
  have same : allocated (result b) = allocated b := by unfold allocated;omega
  exact ⟨act,fee,by omega,d.here,same,fun _ => by rw [same]⟩

theorem parent (w : Width b) (room : released b) :
    atoms (result b).ma 83 = atoms b.ma 83 + parentCredit b ∧
    atoms (result b).ma 101 = atoms b.ma 101 + 1 := by
  have sz := w.ma
  obtain ⟨fit,_,_,seq,_⟩ := room
  have limit : atoms b.ma 83 + parentCredit b < 256^8 := by
    unfold parentCredit
    split
    · rename_i yes
      have size := fit yes
      unfold cap at size
      omega
    · rw [Nat.add_zero];exact OwnerDelegate.readBound ..
  have a := block b.ma.raw.data 83 8 _ (by omega) limit
  have c := a.next 101 8 _ (by omega) seq
  exact ⟨(c.before 83 8).trans a.here,c.here⟩

end Program.ReceiptMaterialRightsLedger
