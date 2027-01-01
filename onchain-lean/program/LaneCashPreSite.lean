import LaneCashPreReads

namespace Program.LaneCashPreSite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (bound)
open LaneCashHost (clearing)
open AccountView (keyPtr)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashSerialInput (data)
open LaneCashGeometry (Sizes)
open BankWithdrawalLayout (zone)
open BankWithdrawalTable (tailRows)
open GovernInput (keyAfter)
open CollectTable (input)
open LaneCashPriorState (Prior)
open LaneCashPlacementBounds (above)
variable {s t z : SvmState} {rt : LaneCashHost.Runtime} {p len ctx j : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {used : Nat} {supply : RiskWire.Keys}
    {older : List Key} {h : Input s p len xs keys}

variable (init : Started s z p len ctx xs keys rt.venue used h)
    (pre : Prior (zone (table h) keys) z t ctx (data p xs 5) (fixedRows s p xs)
      (tailRows s p xs) rt.venue older)

open LaneCashPreReads (stable control)
variable (prog : Address.Stored s (OwnerPair.program p xs len) (clearing rt).clearing)

include init prog in
theorem program : Address.Stored (input z) (z.readU64 ctx) rt.venue.runtime.clearing := by
  have mem := (BankLayout.instruction (BankWithdrawalSlot.input h.wire) (Nat.le_refl _)).2.2
  have high : 0x400000000 ≤ (OwnerPair.program p xs len).toNat := mem.above
  rw [init.ptrs.program]
  exact ⟨high,FundEvent.move (keyAfter prog init.frame).bytes (fun _ _ _ => rfl)⟩

include init pre

theorem domain :
    Address.Stored (input t) (keyPtr (t.readU64 (ctx+8))) (fixedRows s p xs).domain.account.key := by
  rw [(control init pre).2.1]
  have lo := h.enough
  have hi : 1 < xs.length := by omega
  have slot := (BankTable.slot (table h) hi).info.address
  have bound := BankTable.bound (table h) hi
  have low : 0x400000000 ≤ (accPtr p xs 1).toNat := bound.base
  have high : 0x400000000 ≤ (keyPtr (accPtr p xs 1)).toNat := by rw [bound.key];omega
  exact ⟨high,FundEvent.move slot.bytes (fun j ge _ => stable init pre j (Nat.le_trans high ge))⟩

include prog

theorem later : Address.Stored (input t) (t.readU64 ctx) rt.venue.runtime.clearing := by
  rw [(control init pre).1]
  have mem := (BankLayout.instruction (BankWithdrawalSlot.input h.wire) (Nat.le_refl _)).2.2
  have high : 0x400000000 ≤ (OwnerPair.program p xs len).toNat := mem.above
  exact ⟨high,FundEvent.move prog.bytes (fun j ge _ => stable init pre j (Nat.le_trans high ge))⟩

theorem site (sz : Sizes (fixedRows s p xs)) (room : 2944 < z.stackSp.toNat)
    (keysOk : LaneCashOracle.Derived rt.venue (fixedRows s p xs) supply)
    (calls : CollectSequence.Addresses t ctx (data p xs 5+53) supply) :
    LaneCashSite.Site t ctx (data p xs 5) (tailRows s p xs) older rt.venue (fixedRows s p xs) supply := by
  have levels := pre.level
  have lo := h.enough
  have hi : 5 < xs.length := by omega
  have low := above (table h) hi
  exact ⟨pre.bank.view,by omega,later init pre prog,domain init pre,(control init pre).2.2.2,
    FundEvent.move (BankTable.slot (table h) hi).data
      (fun j ge _ => stable init pre j (Nat.le_trans low ge)),low,sz.shape,keysOk,calls⟩

end Program.LaneCashPreSite
