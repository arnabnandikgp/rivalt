import MakerExitGuard
import MakerWire

namespace Program.MakerExitBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u : SvmState} {p o a b pid len count : Ptr}
  {owner reg m : Raw} {e : MakerExitRequest.Env} {xs : List SerializedAccSpec}
  {keys : Nat → Key}
open MakerExitRoute MakerExitBound MakerExitLookup
open MakerExitRequest (registrationSeeds marginSeeds authorized)
open BankWire
open BankTable (descriptor)
open MakerWire (row)

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerExitRequest.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 192 ≤ s.stackSp.toNat
  program : BankWire.program s p xs len = e.clearing
  registration : xs.length = 3 → BankOriginal.Unique xs → (row s p xs 1).data.length = 215 →
    regResult s (accPtr p xs 1) (OwnerPair.program p xs len) =
      e.address (registrationSeeds (row s p xs 1))
  margin : xs.length = 3 → BankOriginal.Unique xs →
    ∀ t, MakerExit.registration (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
      (OwnerPair.program p xs len) s = .ok () t →
    (row s p xs 2).data.length = 1698 →
    marginResult t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.program p xs len) =
      e.address (marginSeeds (row s p xs 0) (row s p xs 1) (row s p xs 2))

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : MakerExitRequest.Env) :=
  authorized e (row s p xs 0) (row s p xs 1) (row s p xs 2) = true

variable (h : Context s p xs len e keys)
include h

theorem programId : Address.Stored s (OwnerPair.program p xs len) e.clearing := by
  rw [← h.program]
  exact (BankLayout.instruction h.input.wire h.input.low).2.2

theorem table (orig : BankOriginal.Unique xs) : BankTable.Table s p xs len :=
  ⟨h.input.wire,h.input.low,orig⟩

theorem image {i : Nat} (hi : i < xs.length) (orig : BankOriginal.Unique xs) :
    MakerHeader.Image s (accPtr p xs i) (row s p xs i) := by
  have im := BankTable.slot (table h orig) hi
  exact ⟨im.info,Nat.le_trans h.input.low im.high,im.data,by
    rw [row,BankTable.size];exact UInt64.toNat_lt _⟩

theorem original (ok : gate p len xs s = .ok () t) :
    xs.length = 3 ∧ BankOriginal.Unique xs := by
  obtain ⟨n,one,two⟩ := MakerExitGuard.markers ok
  rw [MakerRoute.countEq h.input.wire] at n
  refine ⟨n,?_⟩
  intro i hi
  match i with
  | 0 =>
    cases d : (descriptor xs 0).isDup
    · rfl
    obtain ⟨j,lt,_⟩ := (h.serial.repeated _ hi).mp d
    omega
  | 1 => exact BankDescriptor.original h.input hi (BankObserved.initial _) one
  | 2 => exact BankDescriptor.original h.input hi (BankObserved.initial _) two
  | i+3 => omega

theorem order (three : xs.length = 3) (orig : BankOriginal.Unique xs)
    (ok : Prepared s p xs e) :
    (data (accPtr p xs 1)).toNat + 215 ≤ (data (accPtr p xs 2)).toNat := by
  have size := (MakerExitRequest.limits ok).1
  rw [row,BankTable.size] at size
  have bounds := BankSpan.disjoint (BankTable.bound (i := 1) (table h orig) (by omega))
    (BankTable.bound (i := 2) (table h orig) (by omega))
  rw [← size]
  exact bounds.2

end Program.MakerExitBank
