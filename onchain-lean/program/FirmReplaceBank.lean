import FirmReplaceGuard

namespace Program.FirmReplaceBank
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u v post : SvmState} {p o a b c pid ix len count : Ptr}
  {owner reg cap book out : Raw} {e : FirmRule.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open BankWire
open MakerWire (row)
open BankTable (descriptor)
open FirmReplaceRoute
open FirmWriteRule (records registered publish)

abbrev roles (p len : Ptr) (xs : List SerializedAccSpec) :=
  FirmPermit.identity (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (OwnerPair.program p xs len)

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : FirmRule.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 344 < s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  program : BankWire.program s p xs len = e.clearing
  slot : s.slot = e.slot
  time : s.unixTimestamp = e.time
  service : xs.length = 4 → (descriptor xs 1).isDup = false → (descriptor xs 2).isDup = false →
    records e (row s p xs 1) (row s p xs 2) = true →
    FirmPermit.Service s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) (row s p xs 1) (row s p xs 2) e
  lookup : xs.length = 4 → BankOriginal.Unique xs → ∀ t, roles p len xs s = .ok () t →
    (row s p xs 3).data.length = 1750 →
    FirmLookup.result t (accPtr p xs 3) (OwnerPair.program p xs len) =
      e.address (FirmRule.seeds (row s p xs 3))
  prior : xs.length = 4 → BankOriginal.Unique xs →
    FirmRule.authorized e (row s p xs 0) (row s p xs 3) = true →
    FirmDecode.size ((row s p xs 3).data.drop 187) ≤ 1563

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : FirmRule.Env) :=
  records e (row s p xs 1) (row s p xs 2) = true ∧
  registered e (row s p xs 0) (row s p xs 1) (row s p xs 2) = true ∧
  FirmRule.authorized e (row s p xs 0) (row s p xs 3) = true ∧
  key (row s p xs 3) 10 = (row s p xs 2).account.key ∧
  key (row s p xs 3) 42 = (row s p xs 0).account.key ∧ 16 ≤ len.toNat

variable (h : Context s p xs len e keys)
include h

theorem programId : Address.Stored s (OwnerPair.program p xs len) e.clearing := by
  rw [← h.program]
  exact (BankLayout.instruction h.input.wire h.input.low).2.2

theorem table (orig : BankOriginal.Unique xs) : BankTable.Table s p xs len :=
  ⟨h.input.wire,h.input.low,orig⟩

theorem image {i : Nat} (hi : i < xs.length) (orig : (descriptor xs i).isDup = false) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := (BankSlot.setup h.input.wire h.input.low (BankTable.member hi) orig).1
  exact ⟨im.info,Nat.le_trans h.input.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem original (ok : gate p len xs s = .ok () t) :
    xs.length = 4 ∧ BankOriginal.Unique xs := by
  obtain ⟨n,ma,mb,headers,u,step,mc⟩ := FirmReplaceGuard.markers ok
  rw [MakerRoute.countEq h.input.wire] at n
  have payer : (descriptor xs 0).isDup = false := by
    cases d : (descriptor xs 0).isDup
    · rfl
    obtain ⟨j,lt,_⟩ := (h.serial.repeated 0 (by omega)).mp d
    omega
  have ra := BankDescriptor.original h.input (by omega) (BankObserved.initial _) ma
  have ca := BankDescriptor.original h.input (by omega) (BankObserved.initial _) mb
  have hi := image h (by omega) ra
  have hj := image h (by omega) ca
  have valid := ((FirmPermitHeader.both (e := e) hi hj (programId h) s).mp headers).1
  have who := image h (by omega) payer
  have test := FirmPermit.spec (owner := row s p xs 0) who.info.address hi hj valid
    (by have := h.room;omega) (h.service n ra ca valid)
  have ba := BankDescriptor.original h.input (by omega) (test.frame _ step) mc
  refine ⟨n,?_⟩
  intro i hi
  match i with
  | 0 => exact payer
  | 1 => exact ra
  | 2 => exact ca
  | 3 => exact ba
  | i+4 => omega

end Program.FirmReplaceBank
