import BankRegSearch

namespace Program.BankExecWindow
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open RegisterExec
abbrev opened (s w : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (j : Nat) (b : UInt8) :=
  RegisterExec.Open s w (accPtr p xs 0) (accPtr p xs (j-1)) (accPtr p xs j)
    (accPtr p xs (j+1)) (OwnerPair.program p xs len) b

/- Only the fresh payer, destination and System need to be original
at this point. The financial record may still be a duplicate. A
successful System creation zeroes the destination before caller writes. -/
structure Prefix (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (j : Nat) : Prop where
  wire : BankObserved.Input s p xs len
  idx : j < xs.length
  later : 1 < j
  payer : (descriptor xs 0).isDup = false
  dst : (descriptor xs j).isDup = false
  frame : ∀ b w, opened s w p xs len j b →
    Call s w (accPtr p xs 0) (accPtr p xs j) 124 ∧
    w.stackSp.toNat+416 = s.stackSp.toNat ∧
    BytesAt w (AccountView.dataPtr (accPtr p xs j)) (Creation.zeros 124)

variable (h : Prefix s p xs len j)
include h

theorem keyGap :
    (AccountView.keyPtr (accPtr p xs (j-1))).toNat+32 ≤ (AccountView.dataPtr (accPtr p xs j)).toNat := by
  have idx := h.idx
  have later := h.later
  have lo := BankRegWindow.order h.wire (i := j-1) (by omega) (Nat.le_of_lt idx)
  have off := (BankSpan.bounds h.wire.wire (BankTable.member idx) h.dst).data
  have limit := (AccountView.dataPtr (accPtr p xs j)).toNat_lt
  have key : (AccountView.keyPtr (accPtr p xs (j-1))).toNat = (accPtr p xs (j-1)).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  omega

theorem window (op : opened s w p xs len j b)
    (saved : save (accPtr p xs (j-1)) (accPtr p xs j) b w = .ok () t) :
    Window s t p xs len j ∧ t.stackSp.toNat+416 = s.stackSp.toNat := by
  obtain ⟨call,level,zero⟩ := h.frame b w op
  have left := keyGap h
  have high := h.wire.wire.aboveAccLo
  have idx := h.idx
  have later := h.later
  have top := (AccountView.dataPtr (accPtr p xs j)).toNat_lt
  have off := (BankSpan.bounds h.wire.wire (BankTable.member idx) h.dst).data
  have ord := BankRegWindow.order h.wire (i := j-1) (by omega) (Nat.le_of_lt idx)
  have key : (AccountView.keyPtr (accPtr p xs (j-1))).toNat = (accPtr p xs (j-1)).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have start := h.wire.wire.accPtr_toNat (k := j-1) (by omega)
  have low := h.wire.low
  have image := BankWire.stored (s := w) (p := AccountView.keyPtr (accPtr p xs (j-1)))
    (by omega) (by omega)
  obtain ⟨_,action,write,sp⟩ := RegisterExec.written zero image.bytes (.inr left) b
  rw [saved] at action
  cases action
  exact ⟨afterSave h.wire idx later h.payer h.dst call write sp,by rw [sp,level]⟩

omit h in
theorem readUser {mode : UInt8} {fault : Ptr}
    (ok : Register.user q pid mode fault t = .ok () u) : Checked t q pid 1698 := by
  simp only [Register.user,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,first,_⟩ := ok
  exact (BankObserved.header first).1

omit h in
theorem readLayout (ok : Register.layout q pid t = .ok () u) : Checked t q pid 64 := by
  simp only [Register.layout,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,first,_⟩ := ok
  exact (BankObserved.header first).1

end Program.BankExecWindow
