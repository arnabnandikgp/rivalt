import ReceiptMaterialRightsPost

namespace Program.ReceiptMaterialRightsRetire
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptMaterialData (Width)
open ReceiptFinalHistorical
open FlatDefaultRead (block)
variable {b : Bundle}

structure Record (b : Bundle) : Prop where
  size : (recordImage b).length = b.ex.raw.data.length
  clear : Wire.read (recordImage b) 81 1 = 0
  sequence : Wire.read (recordImage b) 108 8 = atoms b.ex 108 + 1
  nonce : Wire.read (recordImage b) 116 8 = atoms b.ex 116 + 1

theorem record (w : Width b) (room : released b) : Record b := by
  have sz := w.ex
  obtain ⟨_,_,_,_,_,ok,last,_,_⟩ := room
  have a := block b.ex.raw.data 81 1 0 (by omega) (by decide)
  have c := a.next 82 2 0 (by omega) (by decide)
  have d := c.next 84 8 0 (by rw [a.length];omega) (by decide)
  have e := d.next 92 16 0 (by rw [c.length,a.length];omega) (by decide)
  have f := e.next 108 8 _ (by rw [d.length,c.length,a.length];omega) ok
  have g := f.next 116 8 _ (by rw [e.length,d.length,c.length,a.length];omega) last
  have len : (recordImage b).length = b.ex.raw.data.length :=
    g.length.trans (f.length.trans (e.length.trans (d.length.trans (c.length.trans a.length))))
  exact ⟨len,(g.before 81 1).trans ((f.before 81 1).trans ((e.before 81 1).trans
    ((d.before 81 1).trans ((c.before 81 1).trans a.here)))),
    (g.before 108 8).trans f.here,g.here⟩

/-- The actual output no longer contains a frozen marker, even when other
members remain and a caller supplies fresh signers or address services. -/
theorem retired (w : Width b) (room : released b) :
    byte (result b).ex.raw 81 = 0 ∧
    atoms (result b).ex 108 = atoms b.ex 108 + 1 ∧
    atoms (result b).ex 116 = atoms b.ex 116 + 1 ∧
    ∀ rt' msg', ¬ accept rt' msg' (result b) := by
  have h := record w room
  have clear : byte (result b).ex.raw 81 = 0 := congrArg UInt8.ofNat h.clear
  refine ⟨clear,h.sequence,h.nonce,?_⟩
  intro rt' msg' again
  have live := again.2.2.1.2.2.2.1.2.2.2.2.2.1
  rw [clear] at live
  contradiction

end Program.ReceiptMaterialRightsRetire
