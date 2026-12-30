import BankMarginSigned
import CreateSigning

namespace Program.BankCreationAccess
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

structure Parents (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) : Prop where
  protocol : GovernCheck.Derives e (row s p xs 1) [Creation.seed "cfg"]
    (GovernLookup.protocolResult s (accPtr p xs 1) (OwnerPair.program p xs len))
  domain : ∀ t, GovernLookup.protocolKey (accPtr p xs 1) (OwnerPair.program p xs len) s = .ok () t →
    GovernCheck.Derives e (row s p xs 2) [Creation.seed "domain",field (row s p xs 2) 10 2]
      (GovernLookup.domainResult t (accPtr p xs 2) (OwnerPair.program p xs len))

theorem authority (bank : BankInput s p xs len e keys op)
    (tab : Table s p xs len) (many : 3 ≤ xs.length)
    (pre : BankParents.Parents xs (receiver s p xs len)) (svc : Parents s p xs len e) :
    GovernRoot.Linked s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
  have data {j n : Nat} (idx : j < xs.length) (v : Field xs j n (receiver s p xs len)) :
      Data xs j n := ⟨idx,v.width,bank.passive _ idx v.original v.owner⟩
  exact BankAuthority.linked ⟨tab,bank.id,Nat.le_trans (by decide) bank.wire.room,
    data (by omega) pre.config,data (by omega) pre.domain,svc.protocol,svc.domain⟩

theorem preserved (wire : BankObserved.Input s p xs len) (many : 0 < xs.length)
    (first : (descriptor xs 0).isDup = false) (f : Frame s t used) :
    funds t (accPtr p xs 0) = BankSetupLedger.cash xs 0 :=
  congrArg UInt64.toNat (BankSetupFresh.view wire f many first).funds

theorem bodyBytes (tab : Table s p xs len) (idx : j < xs.length)
    (f : Frame s t used) (call : Call t w (accPtr p xs 0) (accPtr p xs j) n)
    (size : n.toNat ≤ 10240) {tag payload : Bytes} (head : tag.length = 8)
    (pos : 0 < payload.length)
    (data : BytesAt s (OwnerPair.message p xs) (tag ++ payload)) :
    BytesAt w (OwnerPair.message p xs+8) payload := by
  have first := BankSetupSpace.message tab idx size
  have below := (BankLayout.instruction tab.wire tab.below).1
  have position := BankRegion.offset tab idx
  unfold GovernRoute.data at first position
  have ownerAt := BankSetupRegion.owner tab idx
  have pay := BankSetupSpace.before tab (Nat.zero_le j) idx
  unfold GovernRoute.data at pay
  have fits := data.fits
  rw [List.length_append,head] at fits
  have move : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have level := f.level
  refine ⟨by omega,?_⟩
  intro k hk
  have atPtr : (OwnerPair.message p xs+8+UInt64.ofNat k).toNat =
      (OwnerPair.message p xs+8).toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  rw [call.keep _ (by omega) (by unfold BankSetupMap.Outside inSpanNat;constructor <;> omega),
    f.keep _ (by omega),UInt64.add_assoc,show (8:Ptr) = UInt64.ofNat 8 by rfl,
    ← UInt64.ofNat_add,data.data _ (by rw [List.length_append,head];omega),
    List.getElem_append_right (by omega)]
  simp [head]

end Program.BankCreationAccess
