import PlacementBankCheck

namespace Program.PlacementBankInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open PlacementBank
open BankTable (descriptor member Data)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

def slots (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) : Slots :=
  ⟨accPtr p xs 0,accPtr p xs 1,accPtr p xs 2,accPtr p xs 3,accPtr p xs 4,
   accPtr p xs 5,accPtr p xs 6,accPtr p xs 7,accPtr p xs 8,accPtr p xs 9,
   OwnerPair.program p xs len⟩

def rows (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) : Rows :=
  let atSlot := BankTable.record s p xs
  ⟨atSlot 0,atSlot 1,atSlot 2,atSlot 3,atSlot 4,atSlot 5,atSlot 6,atSlot 7,atSlot 8,atSlot 9⟩

/-- No constraint on the original/duplicate markers of the remaining
accounts. No assumption that the signer or writable flags are set. -/
structure Input (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) : Prop where
  wire : ValidSerializedInput s p xs len
  low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  room : 752 ≤ s.stackSp.toNat
  receiver : BankWire.program s p xs len = e.runtime.clearing
  many : 10 ≤ xs.length
  original : ∀ i, i < 10 → (descriptor xs i).isDup = false
  dom : Data xs 1 82
  sig : Data xs 2 76
  market : Data xs 3 83
  status : Data xs 4 51
  risk : Data xs 5 243
  layout : Data xs 6 64
  ma : Data xs 7 1698
  exec : Data xs 8 124
  service : Responses s (slots p xs len) e (rows s p xs)

variable (h : Input s p xs len e)
include h

theorem slot (hi : i < 10) :
    BankSlot.Slot s (accPtr p xs i) (BankTable.record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup h.wire h.low (member (Nat.lt_of_lt_of_le hi h.many)) (h.original _ hi)).1

theorem image (hi : i < 10) (info : Data xs i n) :
    Image s (accPtr p xs i) (BankTable.record s p xs i) :=
  (slot h hi).image h.low (by
    change ((descriptor xs i).isExecutable != 0) = false
    rw [info.passive]
    rfl)

theorem images : Images s (slots p xs len) e (rows s p xs) := by
  have id := (BankLayout.instruction h.wire h.low).2.2
  rw [h.receiver] at id
  have signer := slot h (i:=0) (by decide)
  have order := slot h (i:=9) (by decide)
  exact ⟨id,signer.info.marker,signer.signer,
    image h (by decide) h.dom,
    image h (by decide) h.sig,
    image h (by decide) h.market,
    image h (by decide) h.status,
    image h (by decide) h.risk,
    image h (by decide) h.layout,
    image h (by decide) h.ma,
    image h (by decide) h.exec,
    BankTable.size.trans h.dom.width,
    BankTable.size.trans h.sig.width,
    BankTable.size.trans h.market.width,
    BankTable.size.trans h.status.width,
    BankTable.size.trans h.risk.width,
    BankTable.size.trans h.layout.width,
    BankTable.size.trans h.ma.width,
    BankTable.size.trans h.exec.width,
    order.info,order.writable,order.flag,h.room⟩

theorem fixed :
    Spec s (PlacementRoute.headers p len xs s) 752 (PlacementBankCheck.Rule e (rows s p xs)) :=
  PlacementBankCheck.checked (images h) h.service

end Program.PlacementBankInput
