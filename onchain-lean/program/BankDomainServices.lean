import BankDomainMap

namespace Program.BankDomainServices
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateDomainFlow (Slots Trace dom vault ledger total)
open CreateDomainRoute (root)
open CreateDomainLookup (buf domArgs authArgs vaultArgs cashArgs)
open CreateDomainHost
variable {v w z post : SvmState} {db ab vb lb b : UInt8} {n q pid : Ptr} {used k : Nat} {x : Slots}
open BankDomainStage
open BankDomainStart
open BankDomainMap BankDomainArea
variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh
variable (auth : root (layout p xs len) s = .ok () t)
include auth

theorem mapping :
    let a := row s p xs
    CreateDomainFlow.Context t (layout p xs len) e (a 0) (a 2) (a 3) (a 4) (a 5) (a 6) (a 7) (a 8)
      (number s p xs len) := by
  have cnt : xs.length = 9 := sh.fits.1
  have wire := h.bank.wire
  have svc := h.service sh
  let msg := OwnerPair.message p xs
  refine ⟨?_,?_,?_,?_⟩
  · have room : 160 ≤ t.stackSp.toNat := by have := (frame h sh auth).level;have := h.room;omega
    exact mapped room (domArea room msg) (by decide : (2:Ptr) ≤ 5)
      (BankDomainMeta.fresh wire (start h sh auth) cnt (by omega) (by decide) sh.domain)
      (svc.domain t auth)
  · intro db u first
    obtain ⟨st,r,_⟩ := allocated h sh auth first
    have addr := (BankDomainMeta.slot wire st (by omega) (.inr (by decide)) sh.signer).info
    have room : 160 ≤ u.stackSp.toNat := by omega
    exact ⟨addr.marker,BankDomainSearch.mapped room (authArea room msg) (by decide : (3:Ptr) ≤ 5)
      addr.address (svc.signer t u db auth first)⟩
  · intro db u ab v first sign
    obtain ⟨st,room,rent,funds⟩ := checked h sh auth first sign
    obtain ⟨derive,service⟩ := svc.token t u v db ab auth first sign
    have fresh := BankDomainMeta.fresh wire st cnt (by omega) (by decide) sh.token
    have mint := BankDomainMeta.slot wire st (by omega) (.inl rfl) sh.mint
    have token := BankDomainMeta.slot wire st (by omega) (.inr (by decide)) sh.program
    have area := vaultArea room (accPtr p xs 2) msg
    refine ⟨⟨fresh,⟨h.classic,mint.info,token.info,token.executable,by
      rw [BankTable.size];exact UInt64.toNat_lt _⟩,
      BankDomainSearch.mapped room area (by decide : (4:Ptr) ≤ 5) fresh.dest.address derive,
      ?_,service.available,service.installed⟩,rent,funds⟩
    intro ready tok b r search
    refine ⟨?_,service.bank ready tok b r search⟩
    obtain ⟨a,yes,rfl⟩ := BankDomainSearch.success search
    exact (BankRegSearch.preserved area yes).2
  · intro db u ab v vb w first sign second
    obtain ⟨st,_,rent,_⟩ := checked h sh auth first sign
    obtain ⟨call,stack⟩ := h.calls.two t u v w db ab vb auth first sign second
    have stage := next wire st (by omega : 5 < xs.length) (by decide) (by decide)
      sh.domain.1.payer sh.token.1.dst call (by decide : (165:Ptr).toNat ≤ 10240)
    have room : 160 ≤ w.stackSp.toNat := by omega
    exact ⟨mapped room (cashArea room msg) (by decide : (3:Ptr) ≤ 5)
      (BankDomainMeta.fresh wire stage cnt (by omega) (by decide) sh.cash)
      (svc.cash t u v w db ab vb auth first sign second),call.schedule.trans rent⟩

end Program.BankDomainServices
