import MakerRoute
import BankDescriptor

namespace Program.MakerWire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
variable {s t u post : SvmState} {p book acc actor ix clk : Ptr} {e : MakerRule.Env}
    {q : Terms} {a b who : Raw} {msg : Bytes} {epoch prev anchor slot time code : Ptr}
open MakerDynamic
open GovernInput GovernCheck
variable {pid len count : Ptr} {xs : List SerializedAccSpec} {keys : Nat → Key}
open BankWire BankTable MakerGuard MakerRoute
abbrev row := BankTable.record

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 336 ≤ s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  program : BankWire.program s p xs len = e.program
  slot : s.slot = e.slot
  time : s.unixTimestamp.toBitVec.toInt = e.unix
  service : xs.length = 3 → (descriptor xs 1).isDup = false →
    619 ≤ (row s p xs 1).data.length →
    MakerLookup.bookResult s (accPtr p xs 1) (OwnerPair.program p xs len) =
      e.address (bookSeeds (row s p xs 1))
  price : xs.length = 3 → BankOriginal.Unique xs →
    ∀ t, MakerPublish.book (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t →
    82 ≤ (row s p xs 2).data.length →
      MakerLookup.priceResult t (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.program p xs len) =
        e.address (priceSeeds (row s p xs 1) (row s p xs 2))

variable (h : Context s p xs len e keys)
include h

theorem id : Address.Stored s (OwnerPair.program p xs len) e.program := by
  rw [← h.program]
  exact (BankLayout.instruction h.input.wire h.input.low).2.2

theorem image {i : Nat} (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := (BankSlot.setup h.input.wire h.input.low (BankTable.member hi) orig).1
  exact ⟨im.info,Nat.le_trans h.input.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem first (more : 0 < xs.length) : (descriptor xs 0).isDup = false := by
  cases d : (descriptor xs 0).isDup
  · rfl
  obtain ⟨j,lt,_⟩ := (h.serial.repeated _ more).mp d
  omega

theorem access (three : xs.length = 3) (orig : BankOriginal.Unique xs) :
    MakerAccess.Input s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) e (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
  have tab : Table s p xs len := ⟨h.input.wire,h.input.low,orig⟩
  have actor := BankTable.slot (i := 0) tab (by omega)
  have price := BankTable.slot (i := 2) tab (by omega)
  have room := h.room
  exact ⟨actor.signer,price.writable,price.flag,id h,image h (by omega) (orig 1 (by omega)),
    image h (by omega) (orig 2 (by omega)),by omega,
    h.service three (orig 1 (by omega)),
    h.price three orig⟩

end Program.MakerWire
