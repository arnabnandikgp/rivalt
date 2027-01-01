import ReceiptMaterialRightsCash
import ReceiptMaterialRightsRetire

namespace Program.ReceiptMaterialRights
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open ReceiptMaterialRule
open ReceiptFinalHistorical
variable {rt : StartRule.Runtime} {msg : Bytes} {b z : Bundle}

open ReceiptMaterialRightsMath (balanced payout)
open ReceiptMaterialRightsPost (Next preserved)
open ReceiptMaterialRightsRetire (retired)
open ReceiptMaterialRightsLedger (Ledger ledger parent)
open ReceiptMaterialRightsCash (Position position choice residual)

structure Conserved (b z : Bundle) : Prop where
  books : Ledger b z
  position : Position b z
  progress : Next b z
  marker : byte z.ex.raw 81 = 0
  retry : ∀ rt' msg', ¬ accept rt' msg' z
  journal : ∀ T S X : Int,
    (T - value b) - (S - credit b) + (X - cancelled b) = T - S + X
  parent : atoms z.ma 83 = atoms b.ma 83 + parentCredit b
  owner : trader b → atoms z.ma 83 = atoms b.ma 83 + whole b ∧
    atoms z.ip 45 = 0 ∧ atoms z.ip 149 = 0 ∧ prior z = dust b ∧
    atoms z.res 92 = atoms b.res 92 + 1
  lane : ¬ trader b → atoms z.ma 83 = atoms b.ma 83 ∧
    atoms z.ip 45 = whole b ∧ atoms z.ip 149 = dust b ∧ prior z = 0
  exact : (atoms z.ma 83 + atoms z.ip 45) * scale + prior z + atoms z.ip 149 =
    atoms b.ma 83 * scale + prior b + credit b
  fraction : prior z + atoms z.ip 149 < scale

theorem exactUnits (a q d c r k : Nat) (extra : Bool)
    (eq : q * k + d = r + c) :
    (a + (if extra then q else 0) + (if extra then 0 else q)) * k +
      (if extra then d else 0) + (if extra then 0 else d) = a * k + r + c := by
  cases extra <;> simp only [Bool.false_eq_true,ite_false,ite_true,Nat.add_zero,
    Nat.add_mul,Nat.add_assoc,eq]

theorem combine (books : Ledger b z) (pos : Position b z) (progress : Next b z)
    (clear : byte z.ex.raw 81 = 0) (again : ∀ rt' msg', ¬ accept rt' msg' z)
    (author : b.extra = true ↔ trader b)
    (par : atoms z.ma 83 = atoms b.ma 83 + parentCredit b)
    (small : prior z = if b.extra then dust b else 0)
    (next : b.extra = true → atoms z.res 92 = atoms b.res 92 + 1) : Conserved b z := by
  obtain ⟨eq,limit⟩ := payout b
  refine ⟨books,pos,progress,clear,again,balanced b,par,?_,?_,?_,?_⟩
  · intro traderOK
    have yes := author.mpr traderOK
    simp only [par,pos.balance,pos.fraction,small,parentCredit,positionCredit,positionDust,
      yes,ite_true,true_and]
    exact next yes
  · intro lane
    have no : b.extra ≠ true := fun yes => lane (author.mp yes)
    simp [par,pos.balance,pos.fraction,small,parentCredit,positionCredit,positionDust,no]
  · rw [par,pos.balance,pos.fraction,small]
    exact exactUnits _ _ _ _ _ _ b.extra eq
  · rw [pos.fraction,small]
    cases yes : b.extra <;> simp [positionDust,yes,limit]

/-- The old position is already closed economically. Its cash participates
in the frozen value, so adding its previous balance again would duplicate it. -/
theorem conserved (h : accept rt msg b) : Conserved b (result b) := by
  obtain ⟨_,_,setupOK,ok,ret,room⟩ := h
  have w := ReceiptMaterialData.width setupOK.1
  have tailOK := setupOK.2.2.2.2.2
  have author := (choice tailOK).1
  obtain ⟨clear,_,_,again⟩ := retired w room
  have pos := position w room
  have par := (parent w room).1
  obtain ⟨small,next⟩ := residual tailOK ret
  exact combine (ledger w room) pos (preserved w ok room) clear again author par small next

end Program.ReceiptMaterialRights
