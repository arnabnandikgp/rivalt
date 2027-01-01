import ReceiptFinalBank

namespace Program.ReceiptFinalDecision
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
variable {ev : List Bytes}

theorem rowsOf (n : rows.length = 14) : ∃ b : Bundle, rows = b.list := by
  match rows with
  | [d,m,i,mint,a,v,l,x,w,pool,j,tok,r,g] => exact ⟨⟨d,m,i,mint,a,v,l,x,w,pool,j,tok,r,g⟩,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_] | _::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_ => simp at n

theorem shape (op : ReceiptFinalRule.unpack rows = some b) : rows = b.list := by
  unfold ReceiptFinalRule.unpack at op
  split at op
  · cases op;rfl
  · contradiction

theorem attempted :
    attempt rt msg b.list = some (out,ev) ↔
      admit rt msg b ∧ out = (result b).list ∧ ev = [event b] := by
  have dec : ReceiptFinalRule.unpack b.list = some b := by cases b;rfl
  simp only [attempt,dec,Bind.bind,Option.bind_eq_some_iff,guard,Option.some.injEq,exists_eq_left']
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp [no]

theorem projected (h : attempt rt msg rows = some (out,ev)) :
    ∃ b : Bundle, rows = b.list ∧ admit rt msg b ∧ out = (result b).list ∧ ev = [event b] := by
  cases eq : ReceiptFinalRule.unpack rows with
  | none => simp [attempt,eq] at h
  | some b =>
    have same := shape eq
    rw [same] at h
    exact ⟨b,same,attempted.mp h⟩



def calls (b : Bundle) := if 0 < refund b then [payment b] else []

theorem requested (h : planned rt msg b) :
    called rt msg b.list = calls b := by
  have dec : ReceiptFinalRule.unpack b.list = some b := by cases b;rfl
  simp only [called,dec]
  have sub := (ReceiptFinalReserve.claimsChecked h.2.2.2.2.1).limit
  by_cases pay : 0 < refund b
  · have pos := Nat.lt_of_lt_of_le pay sub
    rw [ite_eq_left ⟨h,pos,pay⟩,calls,ite_eq_left pay]
  · simp only [pay,calls,ite_false,and_false]

end Program.ReceiptFinalDecision
