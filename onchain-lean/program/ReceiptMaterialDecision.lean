import ReceiptMaterialBank

namespace Program.ReceiptMaterialDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
variable {ev : List Bytes}

theorem rowsOf (lo : 8 ≤ rows.length) (hi : rows.length ≤ 9) :
    ∃ b : Bundle, rows = b.list ∧ ReceiptMaterialRule.unpack rows = some b := by
  match rows with
  | [d,m,ma,ip,ex,l,r,g] => exact ⟨⟨d,m,ma,ip,ex,l,r,g,g,false⟩,rfl,rfl⟩
  | [d,m,ma,ip,ex,l,r,g,res] => exact ⟨⟨d,m,ma,ip,ex,l,r,g,res,true⟩,rfl,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_]
  | _::_::_::_::_::_::_::_::_::_::_ => simp at lo hi

theorem shape (op : ReceiptMaterialRule.unpack rows = some b) : rows = b.list := by
  unfold ReceiptMaterialRule.unpack at op
  split at op
  · cases op;rfl
  · cases op;rfl
  · contradiction

theorem attempted (dec : ReceiptMaterialRule.unpack rows = some b) :
    attempt rt msg rows = some (out,ev) ↔
      accept rt msg b ∧ out = (result b).list ∧ ev = [removed b,settled b] := by
  simp only [attempt,dec,Bind.bind,Option.bind_eq_some_iff,guard,Option.some.injEq,exists_eq_left']
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp [no]

theorem projected (h : attempt rt msg rows = some (out,ev)) :
    ∃ b : Bundle, rows = b.list ∧ accept rt msg b ∧
      out = (result b).list ∧ ev = [removed b,settled b] := by
  cases eq : ReceiptMaterialRule.unpack rows with
  | none => simp [attempt,eq] at h
  | some b => exact ⟨b,shape eq,(attempted eq).mp h⟩

end Program.ReceiptMaterialDecision
