import BankSignStart

namespace Program.BankSignRead
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open CreateSign (payer cfg domainPtr dst system)
open BankCreationAccess
open BankSignStart BankSetupLedger
variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh

theorem table : Table s p xs len := ⟨h.bank.wire.wire,h.bank.wire.low,unique sh⟩

theorem link :
    GovernRoot.Linked s (payer p xs) (cfg p xs) (domainPtr p xs) (OwnerPair.program p xs len)
      e (row s p xs 0) (row s p xs 1) (row s p xs 2) :=
  BankCreationAccess.authority h.bank (table h sh) (by have cnt : xs.length = 5 := sh.fits.1;omega)
    sh.parent (h.authority sh)

variable (auth : root p xs len s = .ok () t)
include auth

theorem frame : Frame s t 160 := (GovernRoot.authority (link h sh)).frame _ auth

theorem mapping :
    CreateSingle.Mapping t (CreateSign.args t (domainPtr p xs)) (payer p xs) (dst p xs)
      (system p xs) (OwnerPair.program p xs len) (CreateSign.buf t) 2 76 e
      (row s p xs 0) (row s p xs 3) (row s p xs 4) (CreateSign.seeds (row s p xs 2)) := by
  have cnt : xs.length = 5 := sh.fits.1
  have fr := frame h sh auth
  have input := BankSetupFresh.linked h.bank.wire fr (by omega)
    (by omega : 3 < xs.length) (by omega : 4 < xs.length)
    sh.parent.first sh.fresh.1.dst sh.fresh.1.sys
  rw [sh.fresh.2] at input
  have space := h.room
  have level := fr.level
  have room : 160 ≤ t.stackSp.toNat := by omega
  have scratch := area room (domainPtr p xs)
  have svc := h.service sh t auth
  refine ⟨input,?_,by decide,svc.derives,?_,?_,svc.bank⟩
  · unfold CreateSign.buf
    rw [u64_sub_toNat_noWrap (by exact room),show (160:Ptr).toNat = 160 by rfl]
    have := t.stackSp.toNat_lt
    omega
  · intro z yes
    have key := input.dest.address
    exact (OwnerScratch.keepInput key.bytes key.above (BankRegSearch.preserved scratch yes).1).data
  · intro z yes
    exact (BankRegSearch.preserved scratch yes).2

theorem readback (op : opened t w p xs len b) :
    CreateSign.Readback w (domainPtr p xs) (dst p xs) (OwnerPair.message p xs)
      (row s p xs 2).account.key (chain s p xs len) := by
  have cnt : xs.length = 5 := sh.fits.1
  have tab := table h sh
  have idx : 3 < xs.length := by omega
  have f := frame h sh auth
  have call := h.frame sh t b w auth op
  have data := BankCreateTerms.payload h.bank.wire h.bank.selector sh.fits
  refine ⟨(BankSetupRegion.accountKey tab f call idx (by decide : 0 < 2) (by decide)).bytes,
    bodyBytes tab idx f call (by decide) (tag := CreateSign.tag) rfl
      (by simp [asBytes,Wire.width]) data, BankSetupSpace.key tab (by decide) idx,?_⟩
  have gap := BankSetupSpace.message tab idx (n := 76) (by decide)
  have bound := (BankLayout.instruction h.bank.wire.wire tab.below).2.1.fits
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  have wide : 40 ≤ len.toNat := sh.fits.2
  have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  rw [add]
  exact Nat.le_trans gap (by omega)

end Program.BankSignRead
