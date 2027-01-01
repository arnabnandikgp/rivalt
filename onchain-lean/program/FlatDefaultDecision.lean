import FlatDefaultPrepare
import FlatDefaultReserve
import FlatDefaultSpace

namespace Program.FlatDefaultDecision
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
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open FlatDefaultInput (Images identify)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

theorem rowsOf (n : rows.length = 19) : ∃ b : Bundle, rows = b.list := by
  match rows with
  | [d,m,st,risk,ma,ip,layout,r,i,mint,a,v,l,x,w,pool,j,e,tok] =>
    exact ⟨⟨d,m,st,risk,ma,ip,layout,r,i,mint,a,v,l,x,w,pool,j,e,tok⟩,rfl⟩
  | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] | [_,_,_,_,_] | [_,_,_,_,_,_] | [_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_] | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_] | _::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_::_ => simp at n

theorem shape (op : FlatDefaultRule.unpack rows = some b) : rows = b.list := by
  unfold FlatDefaultRule.unpack at op
  split at op
  · cases op;rfl
  · contradiction

theorem attempted :
    attempt rt slot msg b.list = some (out,ev) ↔
      admit rt slot msg b ∧ out = (result b).list ∧ ev = [event b] := by
  have dec : FlatDefaultRule.unpack b.list = some b := by cases b;rfl
  simp only [attempt,dec,Bind.bind,Option.bind_eq_some_iff,guard,Option.some.injEq,exists_eq_left']
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp [no]

theorem projected (h : attempt rt slot msg rows = some (out,ev)) :
    ∃ b : Bundle, rows = b.list ∧ admit rt slot msg b ∧ out = (result b).list ∧ ev = [event b] := by
  cases eq : FlatDefaultRule.unpack rows with
  | none => simp [attempt,eq] at h
  | some b =>
    have same := shape eq
    rw [same] at h
    exact ⟨b,same,attempted.mp h⟩


theorem calls (h : proposed rt slot msg b) :
    called rt slot msg b.list = FlatDefaultRule.attempted b := by
  have dec : FlatDefaultRule.unpack b.list = some b := by cases b;rfl
  rw [called,dec]
  exact ite_eq_left h

end Program.FlatDefaultDecision
