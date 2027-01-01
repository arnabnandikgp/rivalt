import CancelGateCheck

namespace Program.CancelGateInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open CancelGateBank

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
   accPtr p xs 5,accPtr p xs 6,OwnerPair.program p xs len⟩

def rows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Rows :=
  let atSlot := BankTable.record s p xs
  ⟨atSlot 0,atSlot 1,atSlot 2,atSlot 3,atSlot 4,atSlot 5,atSlot 6⟩

def headers (p len : Ptr) (xs : List SerializedAccSpec) := CancelGateBank.fixed (slots p xs len)

def run (p len height : Ptr) (xs : List SerializedAccSpec) (packed : Bool) :=
  let x := slots p xs len
  CancelGate.check x.actor x.dom x.market x.layout x.ma x.exec x.order x.pid height
    (UInt64.ofNat xs.length) packed

/-- No constraint on the original/duplicate markers of the remaining
accounts. No assumption that the signer or writable flags are set. -/
structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  wire : ValidSerializedInput s p xs len
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  room : 464 ≤ s.stackSp.toNat
  receiver : BankWire.program s p xs len = e.runtime.clearing
  many : 7 ≤ xs.length
  original : ∀ i, i < 7 → (descriptor xs i).isDup = false
  dom : Data xs 1 82
  market : Data xs 2 83
  layout : Data xs 3 64
  ma : Data xs 4 1698
  exec : Data xs 5 124
  service : Responses s (slots p xs len) e (rows s p xs)

variable (h : Input s p xs len e)
include h

theorem slot (hi : i < 7) :
    BankSlot.Slot s (accPtr p xs i) (BankTable.record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup h.wire h.low (member (Nat.lt_of_lt_of_le hi h.many)) (h.original _ hi)).1

theorem image (hi : i < 7) (info : Data xs i n) :
    Image s (accPtr p xs i) (BankTable.record s p xs i) :=
  (slot h hi).image h.low (by
    change ((descriptor xs i).isExecutable != 0) = false
    rw [info.passive]
    rfl)

theorem images : Images s (slots p xs len) e (rows s p xs) := by
  have id := (BankLayout.instruction h.wire h.low).2.2
  rw [h.receiver] at id
  have signer := slot h (i:=0) (by decide)
  have order := slot h (i:=6) (by decide)
  exact ⟨id,signer.info.marker,signer.signer,
    image h (by decide) h.dom,
    image h (by decide) h.market,
    image h (by decide) h.layout,
    image h (by decide) h.ma,
    image h (by decide) h.exec,
    BankTable.size.trans h.dom.width,
    BankTable.size.trans h.market.width,
    BankTable.size.trans h.layout.width,
    BankTable.size.trans h.ma.width,
    BankTable.size.trans h.exec.width,
    order.info,order.writable,order.flag,h.room⟩

theorem fixed :
    Spec s (headers p len xs s) 464 (CancelGateCheck.Rule e (rows s p xs)) :=
  CancelGateCheck.checked (images h) h.service

end Program.CancelGateInput
