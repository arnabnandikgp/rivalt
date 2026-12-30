import MakerManageRoute
import MakerOriginal

namespace Program.MakerManageBank
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule
open MakerManageRoute
open BankWire
open MakerWire (row)
open BankTable (descriptor)

theorem quiet (o a b pid len count : Ptr) :
    BankTrace.Silent (MakerManage.prepare o a b pid len count) := by
  unfold MakerManage.prepare
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.original _ _)
  intro
  apply BankTrace.bind (BankTrace.signature _ _)
  intro
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (MakerIdentity.silent b b pid).1
  intro
  apply BankTrace.bind (MakerManageController.quiet _ _)
  intro
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.require _ _

theorem markers (ok : MakerManage.prepare o a b pid len count s = .ok () t) :
    count.toNat = 3 ∧ s.mem a = ABI.nonDupMarker ∧ s.mem b = ABI.nonDupMarker := by
  simp only [MakerManage.prepare,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireNonDup_ok_iff,
    requireWritable_ok_iff,require_ok_iff,beq_iff_eq] at ok
  obtain ⟨_,⟨_,rfl⟩,_,⟨am,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,head,_,_,_,_,_,_,rfl,_⟩ := ok
  exact ⟨rfl,am,MakerOriginal.bookMarker head⟩

structure Context (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : MakerRule.Env) (keys : Nat → Key) : Prop where
  input : BankObserved.Input s p xs len
  serial : BankAlias.Canonical xs keys
  room : 936 ≤ s.stackSp.toNat
  align : s.stackSp.toNat % 8 = 0
  program : BankWire.program s p xs len = e.program
  slot : s.slot = e.slot
  bookKey : xs.length = 3 → BankOriginal.Unique xs → 619 ≤ (row s p xs 2).data.length →
    MakerLookup.bookResult s (accPtr p xs 2) (OwnerPair.program p xs len) =
      e.address (MakerRule.bookSeeds (row s p xs 2))
  controller : xs.length = 3 → BankOriginal.Unique xs → ∀ t,
    MakerPublish.book (accPtr p xs 2) (OwnerPair.program p xs len) s = .ok () t →
      MakerManageLookup.result t (data (accPtr p xs 2)+106) =
        e.address (seeds (row s p xs 2))

def Prepared (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : MakerRule.Env) :=
  authority e (row s p xs 0) (row s p xs 1) (row s p xs 2) = true ∧ 485 ≤ len.toNat

variable (h : Context s p xs len e keys)
include h

theorem programId : Address.Stored s (OwnerPair.program p xs len) e.program := by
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
  obtain ⟨n,one,two⟩ := markers ok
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

end Program.MakerManageBank
