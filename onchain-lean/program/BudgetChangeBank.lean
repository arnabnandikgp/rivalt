import BudgetChangeRoute
import BudgetChangeFinish

namespace Program.BudgetChangeBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime distinct)
open AccountView (dataPtr)
open BankWire (message)
open CollectSequence (bind)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeHeader (slots)
open BudgetChangeAuthority (Responses run)
open BudgetChangeRoute (body)
open BudgetChangeStore (post untouched)
open StartInput (Input)

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  room : 272 ≤ s.stackSp.toNat
  service : ∀ g c m b tail, rows = g::c::m::b::tail → selected (message s p xs len) →
    distinct g c m b → header rt g c m b → Responses s (slots p len xs) rt c m b

structure Written (s t : SvmState) (a : Ptr) (data msg : Bytes) : Prop where
  image : BytesAt t a (updated data msg)
  fields : BudgetChangeFields.Fields data msg
  frame : ∀ x, s.stackSp.toNat ≤ x.toNat → untouched a x → t.mem x = s.mem x
  quiet : traceOf t = traceOf s

theorem changed (bank : Bank s p len xs rt (g::c::m::b::rest))
    (sel : selected (message s p xs len)) (diff : distinct g c m b) (head : header rt g c m b)
    (op : body p len xs s = .ok () t) :
    ∃ u, run (slots p len xs) s = .ok () u ∧ authorized rt g c m b ∧
        UInt64.ofNat xs.length = 4 ∧ 26 ≤ (message s p xs len).length ∧
        valid b.raw.data (message s p xs len) ∧
        t = post u (dataPtr (accPtr p xs 3)) b.raw.data (message s p xs len) ∧
        Written s t (dataPtr (accPtr p xs 3)) b.raw.data (message s p xs len) := by
  have im := BudgetChangeHeader.images bank.input diff
  have check := BudgetChangeAuthority.checked im head bank.room (bank.service _ _ _ _ _ rfl sel diff head)
  have instr := BankLayout.instruction bank.input.bank.wire bank.input.bank.low
  have size := head.2.2.2.1.2.1
  rw [body,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,h,finish⟩ := op
  have fr := check.frame u h
  have row := (MakerHeader.later im.budget fr).bytes
  have signed := OwnerScratch.keepInput instr.2.1 instr.1 (GovernInput.below fr)
  obtain ⟨n,wide,ok,rfl⟩ := (BudgetChangeFinish.applied (p:=accPtr p xs 3)
    row size signed (BankWire.length ..)).mp finish
  have stored := BudgetChangeStore.stored row size ok
  exact ⟨u,h,check.iff.mp ⟨u,h⟩,n,wide,ok,rfl,
    stored.image,BudgetChangeFields.fields size ok,
    fun x lo no => (stored.frame x no).trans (fr.keep x lo),stored.quiet.trans fr.trace⟩

theorem accepts (bank : Bank s p len xs rt [g,c,m,b])
    (yes : accept rt (message s p xs len) g c m b) :
    GovernProof.Success (body p len xs s) := by
  obtain ⟨sel,diff,head,auth,wide,ok⟩ := yes
  have im := BudgetChangeHeader.images bank.input diff
  have check := BudgetChangeAuthority.checked im head bank.room (bank.service _ _ _ _ _ rfl sel diff head)
  have instr := BankLayout.instruction bank.input.bank.wire bank.input.bank.low
  obtain ⟨u,h⟩ := check.iff.mpr auth
  have fr := check.frame u h
  have row := (MakerHeader.later im.budget fr).bytes
  have signed := OwnerScratch.keepInput instr.2.1 instr.1 (GovernInput.below fr)
  have count : UInt64.ofNat xs.length = 4 := by rw [←bank.input.count];rfl
  rw [body,bind h]
  exact ⟨_,(BudgetChangeFinish.applied row head.2.2.2.1.2.1 signed
    (BankWire.length ..)).mpr ⟨count,wide,ok,rfl⟩⟩

end Program.BudgetChangeBank
