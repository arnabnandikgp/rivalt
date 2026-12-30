import BankIsoSigned
import BankFundMeta
import CreateListEntry

namespace Program.BankCreationCarry
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateList (payer cfg domainPtr marketPtr statePtr system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
variable {v : SvmState} {mb sb : UInt8} {k : Nat}

open BankFundMeta
variable (tab : Table s p xs len)
include tab

theorem slot (idx : i < xs.length) : BankFundSpace.Slot p xs i := by
  have hi := (bound tab idx).data
  have own := BankSetupRegion.owner tab idx
  have pad := growth tab idx
  unfold GovernRoute.data at pad
  exact ⟨(bound tab idx).base,own,coin tab idx,hi,(bound tab idx).key,by omega⟩

variable (idx : i < xs.length) (nz : 0 < i) (small : n.toNat ≤ 10240)
    (low : t.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (call : Call t u (accPtr p xs 0) (accPtr p xs i) n)
include idx nz low call

theorem payerFixed : Fixed t u (accPtr p xs 0) := by
  have place := slot tab (Nat.lt_trans nz idx)
  have sep := boundary tab nz idx (n := 0) (by decide)
  unfold GovernRoute.data at sep
  have limit := (accPtr p xs i).toNat_lt
  have bottom := place.low
  have coin := place.funds
  have data := place.data
  have endAt := (slot tab idx).owner
  have lenOff : (accPtr p xs 0+ABI.accDataLenOffset).toNat = (accPtr p xs 0).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have unchanged (k : Ptr) (above : (accPtr p xs 0).toNat ≤ k.toNat)
      (hi : k.toNat < (accPtr p xs 0).toNat+72 ∨
        (accPtr p xs 0).toNat+80 ≤ k.toNat ∧ k.toNat < (accPtr p xs 0).toNat+88) :
      u.mem k = t.mem k := by
    apply call.keep k (by omega)
    unfold Outside inSpanNat
    constructor <;> omega
  exact ⟨by omega,call.stack,fun k l r => unchanged k l (.inl r),
    fun k l r => unchanged k (by omega) (by omega)⟩

include small

omit nz in
theorem tail (later : i < j) (hi : j < xs.length) :
    Fixed t u (accPtr p xs j) ∧
    u.readU64 (accPtr p xs j+ABI.accLamportsOffset) =
      t.readU64 (accPtr p xs j+ABI.accLamportsOffset) := by
  have bottom := (slot tab hi).low
  have endAt := (slot tab idx).owner
  have atData := (slot tab idx).data
  have full := (AccountView.dataPtr (accPtr p xs j)).toNat_lt
  have data := (slot tab hi).data
  have sep := boundary tab later hi small
  unfold GovernRoute.data at sep
  have first := before tab (Nat.zero_le i) idx
  unfold GovernRoute.data at first
  have same : BankFrame.same t u (accPtr p xs j) 88 := by
    intro x l _
    exact call.keep x (by omega) (by unfold Outside inSpanNat;constructor <;> omega)
  have pos : (accPtr p xs j+ABI.accDataLenOffset).toNat = (accPtr p xs j).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  exact ⟨⟨by omega,call.stack,fun _ l r => same _ l (by omega),
    fun _ l r => same _ (by omega) (by omega)⟩,BankFrame.word same (by omega) 72 (by decide)⟩

theorem linked (later : i < j) (hi : j < xs.length) (sys : i < k) (bound : k < xs.length)
    (view : CreateFresh.Linked t (accPtr p xs 0) (accPtr p xs j) (accPtr p xs k)
      (row s p xs 0) (row s p xs j) (row s p xs k) 0) :
    CreateFresh.Linked u (accPtr p xs 0) (accPtr p xs j) (accPtr p xs k)
      (row s p xs 0) (row s p xs j) (row s p xs k) 0 := by
  have g := payerFixed tab idx nz low call
  obtain ⟨dst,coin⟩ := tail tab idx small low call later hi
  have y := (tail tab idx small low call sys bound).1
  refine ⟨info g view.payer,info dst view.dest,info y view.program,?_,?_,?_,?_,?_,
    coin.trans view.funds,view.size⟩
  · exact (bit g 1 (by decide)) ▸ view.signed
  · exact (bit g 2 (by decide)) ▸ view.debit
  · exact (bit dst 2 (by decide)) ▸ view.credit
  · exact (bit y 3 (by decide)) ▸ view.executable
  · exact (bit dst 3 (by decide)) ▸ view.target

end Program.BankCreationCarry
