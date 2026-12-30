import BankRiskLayoutStart

namespace Program.BankRiskLayoutRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateLayout (payer cfg marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}

open BankRiskLayoutStart BankSetupLedger
variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem pre : Linked s p xs 3 4 0 := by
  have cnt : xs.length = 5 := sh.fits.1
  have a := sh.fresh.1
  have r := BankSetupFresh.linked h.bank.wire (initial s) (by omega)
    (by omega : 3 < xs.length) (by omega : 4 < xs.length) a.payer a.dst a.sys
  rw [sh.fresh.2] at r
  exact r

theorem link :
    CreateLayoutGuard.Protocol s (payer p xs) (cfg p xs) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) := by
  have cnt : xs.length = 5 := sh.fits.1
  have tab := table h sh
  have pid := (BankLayout.instruction tab.wire tab.below).2.2
  rw [h.bank.id] at pid
  have a := BankCreationParent.data h.bank (by omega) sh.config
  exact ⟨BankTable.image tab a,(slot tab (i := 0) (by omega)).info.address,pid,
    BankTable.size.trans a.width,Nat.le_trans (by decide) h.room,h.config sh⟩

theorem market (first : root p xs len s = .ok () t) :
    CreateLayoutGuard.Market t (marketPtr p xs) (OwnerPair.program p xs len) e (row s p xs 2) := by
  have cnt : xs.length = 5 := sh.fits.1
  have f := (CreateLayoutGuard.protocol (link h sh)).frame t first
  exact BankCreationParent.listed h.bank (table h sh) (by omega) sh.market f
    (by have := f.level;have := h.room;omega) (h.market sh t first)

variable (auth : Auth s u p xs len)
include auth

omit sh in
theorem frame : Frame s u 160 ∧ u.rent = s.rent := by
  obtain ⟨t,first,second⟩ := auth
  have room := h.room
  obtain ⟨_,f,a⟩ := BankCreationParent.protocol (by omega) first
  obtain ⟨_,g,c⟩ := BankCreationParent.market (by have := f.level;omega) second
  exact ⟨compose f g,c.trans a⟩

theorem mapping :
    CreateSingle.Mapping s (CreateLayout.args u (marketPtr p xs)) (payer p xs) (dst p xs)
      (system p xs) (OwnerPair.program p xs len) (CreateLayout.buf u) 2 64 e
      (row s p xs 0) (row s p xs 3) (row s p xs 4) (CreateLayout.seeds (row s p xs 2)) := by
  obtain ⟨f,rent⟩ := frame h auth
  have room := h.room
  have level := f.level
  exact BankRegSearch.mapping h.bank.wire (pre h sh) (h.service sh u auth) f rent
    (area (by omega) (marketPtr p xs)) (by decide)

theorem readback (op : opened s u w p xs len b) :
    let bs := args s p xs len
    CreateLayoutEntry.Readback w (payer p xs) (marketPtr p xs) (dst p xs) (OwnerPair.message p xs)
      (row s p xs 2) (tick bs) (cap bs) (shards bs) := by
  have cnt : xs.length = 5 := sh.fits.1
  have tab := table h sh
  have idx : 3 < xs.length := by omega
  have f := (frame h auth).1
  have call := h.frame sh u b w auth op
  have data := BankCreateTerms.payload h.bank.wire h.bank.selector sh.fits
  have bytes := BankSetupRegion.accountData tab f call idx (by decide : 2 < 3)
  have sz : (row s p xs 2).data.length = 83 := BankTable.size.trans sh.market.width
  refine ⟨(RegisterWrite.slice bytes 10 36 (by omega) (by decide)).1,
    bodyBytes tab idx f call (by decide) (tag := CreateLayout.tag) rfl
      (by rw [CreateLayoutStore.size];decide) data,Or.inr ?_,Or.inl ?_,
    before tab (Nat.zero_le 3) idx,before tab (Nat.le_refl 3) idx⟩
  · have gap := BankSetupSpace.separate tab (by decide : 2 < 3) idx (n := 46) (by decide)
    have bound := bytes.fits
    unfold GovernRoute.data at gap bound
    have add : (AccountView.dataPtr (marketPtr p xs)+10).toNat =
        (AccountView.dataPtr (marketPtr p xs)).toNat+10 :=
      u64_add_ofNat_toNat_noWrap (k := 10) (by unfold marketPtr;omega)
    rw [add]
    exact gap
  · have gap := BankSetupSpace.message tab idx (n := 64) (by decide)
    have bound := (BankLayout.instruction h.bank.wire.wire tab.below).2.1.fits
    have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
    have wide : 26 ≤ len.toNat := sh.fits.2
    have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
      u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    rw [add]
    exact Nat.le_trans gap (by omega)

end Program.BankRiskLayoutRead
