import BankRegAuth
import BankSetupRegion

namespace Program.BankRegSpace
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
open BankRegTree BankRegAuth GovernInput BankSetupSpace BankSetupRegion RegisterTree
variable {kind : Kind} {n : Ptr} {used : Nat} {b : UInt8} {w : SvmState}

/- The parent and the signed bytes survive each permitted System call. -/
variable (tab : Table s p xs len) (count : xs.length = 4)
include tab count

theorem gap (size : n.toNat ≤ 10240) (wide : 8 < len.toNat) :
    RegisterChildWrite.Space (slots p xs len) n.toNat := by
  have dst : 2 < xs.length := by omega
  have msg := BankSetupSpace.message tab dst size
  have fit := (BankLayout.instruction tab.wire tab.below).2.1.fits
  have sizeEq : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  refine ⟨BankSetupSpace.before tab (Nat.zero_le 1) (by omega),
    BankSetupSpace.before tab (Nat.le_refl 1) (by omega),?_,
    BankSetupSpace.before tab (Nat.le_refl 2) dst,?_⟩
  · have parent := boundary tab (i := 1) (by decide) dst (n := 34) (by decide)
    exact Nat.le_trans parent (by rw [slots,coin tab dst];omega)
  · simp only [slots]
    have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
      u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    rw [add]
    exact Nat.le_trans msg (by omega)

variable (f : Frame s t used)
    (call : BankSetupMap.Call t w (accPtr p xs 0) (accPtr p xs 2) n)
include f call

theorem key :
    Address.Stored w (AccountView.keyPtr (accPtr p xs 2)) (row s p xs 2).account.key := by
  have idx : 2 < xs.length := by omega
  have addr := keyAfter (slot tab idx).info.address f
  have start := beyond tab idx (by decide)
  have k := (bound tab idx).key
  have next := owner tab idx
  refine ⟨Nat.le_trans call.stack addr.above,
    BankSetupMap.read call addr.bytes addr.above (by omega) ?_⟩
  rw [Wire.width]
  omega

theorem bodyBytes (size : n.toNat ≤ 10240) {tag payload : Bytes} (head : tag.length = 8)
    (pos : 0 < payload.length)
    (data : BytesAt s (OwnerPair.message p xs) (tag ++ payload)) :
    BytesAt w (OwnerPair.message p xs+8) payload := by
  have idx : 2 < xs.length := by omega
  have first := BankSetupSpace.message tab idx size
  have below := (BankLayout.instruction tab.wire tab.below).1
  have position := BankRegion.offset tab idx
  unfold GovernRoute.data at first position
  have ownerAt := owner tab idx
  have pay := BankSetupSpace.before tab (Nat.zero_le 2) idx
  unfold GovernRoute.data at pay
  have fits := data.fits
  rw [List.length_append,head] at fits
  have move : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have level := f.level
  refine ⟨by omega,?_⟩
  intro j hj
  have atPtr : (OwnerPair.message p xs+8+UInt64.ofNat j).toNat =
      (OwnerPair.message p xs+8).toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
  rw [call.keep _ (by omega) (by unfold BankSetupMap.Outside inSpanNat;constructor <;> omega),
    f.keep _ (by omega),UInt64.add_assoc,show (8:Ptr) = UInt64.ofNat 8 by rfl,
    ← UInt64.ofNat_add,data.data _ (by rw [List.length_append,head];omega),
    List.getElem_append_right (by omega)]
  simp [head]

end Program.BankRegSpace
