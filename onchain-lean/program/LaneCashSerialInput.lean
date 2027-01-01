import LaneCashGeometry

namespace Program.LaneCashSerialInput
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts bound)
open Governance (Env)
open AccountView (dataPtr keyPtr)
open LaneCashSample (Message)
open LaneCashEndInput (Extra)
open BankWithdrawalTable (tailRows)
open BankWithdrawalLayout (zone)
open GovernInput (Frame keyAfter below)
open LaneCashAllocate (base)
open BankWire (message)
open LaneCashSerial (fixedRows Input table Started)
open LaneCashProvision (Original)
open LaneCashGeometry (sizes geometry)
variable {s t z : SvmState} {ctx : Ptr} {a : Accounts} {e : Env} {env : FirmRule.Env} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i used : Nat} {k : Key}
    {h : Input s p len xs keys}

def data (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) := dataPtr (accPtr p xs i)

def shardOK (a : Accounts) := LaneCashPrior.shard a < read a.layout.data 54 2

theorem image (h : Input s p len xs keys) (fr : Frame s t used) (hi : i < xs.length) :
    BytesAt t (data p xs i) (BankTable.record s p xs i).data := by
  have slot := BankTable.slot (table h) hi
  exact OwnerScratch.keepInput slot.data (Nat.le_trans h.wire.low slot.high) (below fr)

theorem signed (im : BankObserved.Input s p xs len) (fr : Frame s z used)
    (sz : 33 ≤ (message s p xs len).length) :
    Message z (OwnerPair.message p xs) (message s p xs len) := by
  obtain ⟨lo,src,_⟩ := BankLayout.instruction im.wire im.low
  have high := im.wire.noWrap
  have base : 0x400000000 ≤ p.toNat := im.wire.aboveAccLo
  have atEnd : (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs :=
    im.wire.accPtr_toNat (Nat.le_refl _)
  have off : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
  exact ⟨OwnerScratch.keepInput src lo (below fr),sz,by omega⟩

theorem inputs (init : Started s z p len ctx xs keys e used h)
    (ok : bound env (fixedRows s p xs) (message s p xs len) = true)
    (loc : shardOK (fixedRows s p xs)) (space : 2944 < z.stackSp.toNat)
    (align : z.stackSp.toNat%8 = 0) :
    LaneCashChain.Input (zone (table h) keys) z ctx (data p xs 3) (data p xs 5) (data p xs 8)
      (data p xs 7) (keyPtr (accPtr p xs 5)) (fixedRows s p xs) (tailRows s p xs) env ∧
    Extra z (accPtr p xs 3) (accPtr p xs 5) (accPtr p xs 4) (data p xs 6) (data p xs 8)
      (fixedRows s p xs) ∧ Message z (OwnerPair.message p xs) (message s p xs len) := by
  have shape := sizes ok
  have geo := geometry h shape init.bank.low
  have many := h.enough
  have fr := init.frame
  have src (i : Nat) (hi : i < xs.length) :=
    (keyAfter (BankTable.slot (table h) hi).info.address fr).bytes
  have orig : Original (zone (table h) keys) z ctx (data p xs 3) (data p xs 5)
      (data p xs 8) (keyPtr (accPtr p xs 5)) (fixedRows s p xs) :=
    ⟨geo.bounds,by omega,by rw [init.level];exact Nat.le_refl _,shape.shape,
      init.ptrs.position,src 5 (by omega),image h fr (i:=8) (by omega),
      image h fr (i:=3) (by omega),image h fr (i:=5) (by omega)⟩
  simp only [bound,LaneCashWire.signed,Bool.and_eq_true,decide_eq_true_eq] at ok
  exact ⟨⟨orig,by grind only,init.bank,LaneCashZone.window (table h) h.canonical,by omega,
      image h fr (i:=7) (by omega),shape.layout,loc,geo.left,geo.right⟩,
    ⟨geo.order,src 3 (by omega),src 4 (by omega),⟨image h fr (i:=4) (by omega),shape.lane⟩,
      ⟨image h fr (i:=6) (by omega),shape.budget⟩,shape.linked,space,align⟩,
    signed h.wire fr (by grind only)⟩

end Program.LaneCashSerialInput
