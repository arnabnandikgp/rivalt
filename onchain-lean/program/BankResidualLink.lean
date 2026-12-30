import BankResidualInput

namespace Program.BankResidualLink
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}
open RegisterResidualRoute (domainPtr margin dst payer)
open BankResidualArea

open BankResidualInput
variable (h : Context s p xs len e keys)
include h

theorem link (sh : Shape xs (receiver s p xs len) len) (hash : Registry.Digest) :
    Linked s p xs len .residual e hash := by
  have count : xs.length = 5 := sh.start.fits.1
  have idx : 3 < xs.length := by omega
  have wire := h.input.wire
  have tab : Table s p xs len := ⟨wire.wire,wire.low,unique sh⟩
  have input := fresh wire sh.start
  have room := h.input.room
  have id := (BankLayout.instruction wire.wire wire.low).2.2
  rw [h.input.id] at id
  have dom := BankTable.image tab (n := 82) (i := 1) ⟨by omega,sh.domain.width,
    h.input.passive 1 (by omega) sh.domain.original sh.domain.owner⟩
  have marginInfo := BankTable.image tab (n := 1698) (i := 2) ⟨by omega,sh.user.width,
    h.input.passive 2 (by omega) sh.user.original sh.user.owner⟩
  have size : (row s p xs 2).data.length = 1698 := BankTable.size.trans sh.user.width
  have cfg : CreateMargin.View s (domainPtr p xs) (pidAt p xs len) e (row s p xs 1) :=
    ⟨dom,BankTable.size.trans sh.domain.width,id,by omega,h.domain sh.domain⟩
  have before := RegisterResidualRoute.domain cfg marginInfo size
  refine ⟨wire.wire,count,BankRegTerms.payload wire h.input.selector sh.start.fits,
    input,cfg,marginInfo,size,?_,?_⟩
  · intro t yes
    have f := before.frame t yes
    have lev := f.level
    exact BankRegSearch.mapping wire input (h.creation sh t yes) f (BankResidualArea.before yes).2
      (area (by omega) _ _) (by decide)
  · intro t b w yes op
    have call := (h.frame sh.start t b w yes op).1
    obtain ⟨win,level⟩ := BankResidualInput.window h sh.start yes op
    refine ⟨BankExecStart.user h.input idx (i := 2) (by decide) (by decide) win
      (by omega) sh.user (h.address sh t b w yes op),
      accountKey tab (BankObserved.initial s) call idx (i := 1) (by decide) (by decide),
      BankExecStart.layout tab idx win.stack,BankSetupSpace.key tab (i := 1) (by decide) idx,?_⟩
    have gap := separate tab (i := 2) (by decide) idx (n := 74) (by decide)
    unfold GovernRoute.data at gap
    have top := (AccountView.dataPtr (accPtr p xs 3)).toNat_lt
    have pos : (AccountView.dataPtr (accPtr p xs 2)+42).toNat =
        (AccountView.dataPtr (accPtr p xs 2)).toNat+42 :=
      u64_add_ofNat_toNat_noWrap (k := 42) (by omega)
    unfold margin dst
    omega

theorem contract (hash : Registry.Digest) :
    BankExecOutcome.Contract s p xs len .residual e keys hash (Shape xs (receiver s p xs len) len) :=
  ⟨h.input,fun _ => BankResidualInput.required h,fun sh => sh.start,
    BankResidualInput.unique,fun sh => link h sh hash⟩

end Program.BankResidualLink
