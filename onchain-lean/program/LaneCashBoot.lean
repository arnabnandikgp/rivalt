import LaneCashSerial

namespace Program.LaneCashBoot
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open Governance (Env)
open CollectSequence (bind)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open GovernInput (Frame compose)
open LaneCashAllocate (Slots base boot initialized allocated pointers)
open LaneCashBank (Bank)
open LaneCashSerial (args Input table Started)
variable {s t v z : SvmState} {ctx m : Ptr} {a : Accounts} {e : Env} {p len count cursor rec : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i used : Nat}

theorem booted {a : Slots}
    (step : AccountView.nextCursor rec (initialized t a) = .ok cursor (initialized t a))
    (op : Collect.start (base t) cursor (count-9) (initialized t a) = .ok () z) :
    boot a rec count t = .ok (base t) z := by
  rw [boot,bind (allocated t a),bind step,bind op]
  rfl

variable (h : Input s p len xs keys)
include h

theorem witnessBank (v : CollectView.View z ctx (tailRows s p xs) [])
    (atStart : z.readU64 (ctx+152) = accPtr p xs 9) (hi : ctx.toNat+472 ≤ 0x400000000) :
    Bank (zone (table h) keys) z ctx (tailRows s p xs) [] := by
  have lo := h.enough
  refine ⟨v,?_,BankWithdrawalLayout.sized (table h) h.canonical,
    LaneCashZone.ledgers (table h) keys,hi⟩
  rw [atStart]
  exact BankWithdrawalBuffers.located (table h) h.wire.room h.canonical (i:=9)
    (m:=xs.length-9) (by decide) (by omega)

theorem started (f : Frame s t used) (space : 472 ≤ t.stackSp.toNat)
    (align : t.stackSp.toNat % 8 = 0) (cap : xs.length ≤ 73)
    (slot : s.slot.toNat = e.clock.slot) (now : s.unixTimestamp.toBitVec.toInt = e.clock.time) :
    ∃ z, boot (args p xs len) (accPtr p xs 8) (UInt64.ofNat xs.length) t = .ok (base t) z ∧
      Started s z p len (base t) xs keys e used h := by
  have lo := h.enough
  have low : s.stackSp.toNat ≤ 0x400000000 := h.wire.low
  have level := f.level
  have place := LaneCashAllocate.position space
  have count : (UInt64.ofNat xs.length-9).toNat = (tailRows s p xs).length := by
    have nine : (9:Ptr).toNat = 9 := rfl
    have width : (UInt64.ofNat xs.length).toNat = xs.length := by
      rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
    rw [UInt64.toNat_sub_of_le _ 9 (UInt64.le_iff_toNat_le.mpr (by omega)),nine,width,
      BankWithdrawalTable.length]
  let a := args p xs len
  have g := compose f (pointers a space).2
  have tab : CollectTable.Table (initialized t a) (accPtr p xs 9) (tailRows s p xs) :=
    BankWithdrawalTable.table h.wire h.witness g (by decide) (by omega)
  have step := BankWithdrawalCursor.next (i:=8) h.wire g (by omega)
  have distinct := BankWithdrawalTable.nodup (s:=s) (p:=p) (i:=9) (m:=xs.length-9)
    h.witness h.canonical (by omega)
  obtain ⟨time,stamp⟩ := BankReleaseBoot.clock (e:=e) g slot now
  obtain ⟨z,op,init,atStart⟩ := CollectStart.start (ctx:=base t) (c:=e.clock) tab count
    distinct (by rw [BankWithdrawalTable.length];omega) (Nat.le_refl _) (by omega) (by omega)
    time stamp
  obtain ⟨ptrs,frame⟩ := LaneCashAllocate.later init space
  exact ⟨z,booted step op,compose f frame,init.level,ptrs,
    witnessBank h init.view atStart (by omega),init.time,init.empty⟩

end Program.LaneCashBoot
