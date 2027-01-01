import LaneCashRights

namespace Program.LaneCashFixed
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (roles)
open GovernInput (Frame)
open BankTable (descriptor record)
open LaneCashSerial (fixedRows)
variable {s t : SvmState} {p len pid : Ptr} {xs : List SerializedAccSpec} {i used : Nat}
    {e : FirmRule.Env}

def Fixed (xs : List SerializedAccSpec) := ∀ i, i < 9 → (descriptor xs i).isDup = false

structure View (s : SvmState) (p len pid : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) : Prop where
  wire : BankObserved.Input s p xs len
  many : 9 ≤ xs.length
  fixed : Fixed xs
  distinct : ((roles (fixedRows s p xs)).map (·.account.key)).Nodup
  program : Address.Stored s pid e.clearing
  space : 824 ≤ s.stackSp.toNat

variable (v : View s p len pid xs e)
include v

theorem slotAt (hi : i < 9) :
    BankSlot.Slot s (accPtr p xs i) (record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup v.wire.wire v.wire.low (BankTable.member (Nat.lt_of_lt_of_le hi v.many))
    (v.fixed _ hi)).1

theorem raw (fr : Frame s t used) (hi : i < 9) :
    MakerHeader.Image t (accPtr p xs i) (record s p xs i) := by
  have im := slotAt v hi
  exact MakerHeader.later ⟨im.info,Nat.le_trans v.wire.low im.high,im.data,
    by rw [BankTable.size];exact UInt64.toNat_lt _⟩ fr

theorem flag (fr : Frame s t used) (hi : i < 9) :
    t.readU8 (accPtr p xs i+ABI.accIsWritableOffset) ≠ 0 ↔
      (record s p xs i).account.writable = true := by
  have im := slotAt v hi
  rw [SvmState.readU8,fr.keep _ im.flag]
  exact im.writable

theorem passive (fr : Frame s t used) (hi : i < 9)
    (no : (record s p xs i).executable = false) :
    GovernInput.Image t (accPtr p xs i) (record s p xs i) :=
  GovernInput.after ((slotAt v hi).image v.wire.low no) fr

end Program.LaneCashFixed
