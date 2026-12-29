import BankIsoShape

namespace Program.BankIsoRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankIsoStart BankSetupLedger
open BankIsoShape
variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem view (op : opened s w p xs len b) :
    CreateIsoGuard.View w (payer p xs) (marginPtr p xs) (marketPtr p xs) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) (row s p xs 2) := by
  have cnt : xs.length = 5 := sh.start.fits.1
  have idx : 3 < xs.length := by omega
  have win := window h sh.start op
  have alloc := (CreateSingle.allocation (mapping h sh.start) op).2
  have space := (h.frame sh.start b w op).2
  have a := BankRegMiddle.view h.bank.wire idx (by decide : 0 < 1) (by decide) win
    sh.margin.original (h.bank.passive _ (by omega) sh.margin.original sh.margin.owner)
  have m := BankRegMiddle.view h.bank.wire idx (by decide : 0 < 2) (by decide) win
    sh.market.original (h.bank.passive _ (by omega) sh.market.original sh.market.owner)
  have svc := h.lookup sh b w op
  refine ⟨⟨⟨BankTable.size.trans sh.margin.width,a.bytes,by omega,a.above,a.writable,
    alloc.id,alloc.signer.bytes.data,a.info,svc.stored⟩,a.dataAccount,svc.canonical⟩,?_⟩
  intro t auth
  have f := (header space auth).2
  exact ⟨after m f,keyAfter alloc.id f,BankTable.size.trans sh.market.width,
    by have := f.level;omega,svc.market t auth⟩

theorem readback (op : opened s w p xs len b) :
    CreateIsoWrite.Readback w (payer p xs) (marginPtr p xs) (marketPtr p xs) (dst p xs)
      (OwnerPair.program p xs len) (OwnerPair.message p xs) e
      (row s p xs 0) (row s p xs 1) (row s p xs 2) (sub s p xs len) := by
  have cnt : xs.length = 5 := sh.start.fits.1
  have tab := table h sh
  have idx : 3 < xs.length := by omega
  have mid : 2 < xs.length := by omega
  have par : 1 < xs.length := by omega
  have call := (h.frame sh.start b w op).1
  have data := BankCreateTerms.payload h.bank.wire h.bank.selector sh.start.fits
  have bytes := BankSetupRegion.accountData tab (initial s) call idx (by decide : 2 < 3)
  have sz : (row s p xs 2).data.length = 83 := BankTable.size.trans sh.market.width
  obtain ⟨id,width⟩ := RegisterWrite.slice bytes 42 4 (by omega) (by decide)
  have below := call.stack
  have msg := BankLayout.instruction tab.wire tab.below
  have bound := msg.2.1.fits
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  have wide : 10 ≤ len.toNat := sh.start.fits.2
  have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have fit := bytes.fits
  unfold GovernRoute.data at fit
  have offset : (AccountView.dataPtr (marketPtr p xs)+42).toNat =
      (AccountView.dataPtr (marketPtr p xs)).toNat+42 :=
    u64_add_ofNat_toNat_noWrap (k := 42) (by unfold marketPtr;omega)
  have above : s.stackSp.toNat ≤ (AccountView.dataPtr (marketPtr p xs)).toNat :=
    Nat.le_trans tab.below (slot tab mid).high
  have g := before tab (Nat.zero_le 1) par
  refine ⟨view h sh op,id,width,bodyBytes tab idx (initial s) call (by decide)
    (tag := CreateIso.tag) rfl (by rw [Wire.width];decide) data,by omega,
    by have := msg.1;omega,Nat.le_trans below (pay tab (by omega)),Nat.le_trans below (pay tab idx),
    g,BankSetupSpace.key tab (Nat.le_refl 1) par,?_,before tab (Nat.le_refl 3) idx,?_,?_,?_⟩
  · have endAt := boundary tab (by decide : 1 < 3) idx (n := 1698) (by decide)
    unfold dst
    rw [coin tab idx]
    exact Nat.le_trans endAt (by omega)
  · rw [offset]
    exact Nat.le_trans (separate tab (by decide : 1 < 2) mid (n := 1698) (by decide)) (Nat.le_add_right _ 42)
  · rw [offset]
    exact separate tab (by decide : 2 < 3) idx (n := 46) (by decide)
  · exact Nat.le_trans (BankSetupSpace.message tab idx (by decide : 157 ≤ 10240)) (by omega)

end Program.BankIsoRead
