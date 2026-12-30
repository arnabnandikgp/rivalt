import BankDomainStart

namespace Program.BankDomainRequired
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

theorem required (h : Context s p xs len e keys) (ok : CreateWire.entry p s = .ok () post) :
    Shape xs (receiver s p xs len) len := by
  have fits := BankCreateExtra.required h.bank.wire h.bank.selector ok
  have cnt : xs.length = 9 := fits.1
  obtain ⟨t,db,u,ab,v,vb,w,lb,z,auth,r,_⟩ := (parsed h fits post).mp ok
  have wire := h.bank.wire
  obtain ⟨cfg,f,_⟩ := BankCreationParent.protocol (Nat.le_trans (by decide) h.room) auth
  have first := r.domain
  rw [dom,Create.domainAccount,bind_ok_iff,OwnerContext.one] at first
  obtain ⟨_,fresh,_⟩ := first
  obtain ⟨a,d,y,zero,_,_⟩ := BankSetupFresh.required wire f (by omega)
    (by omega : 3 < xs.length) (by omega : 8 < xs.length) fresh
  have base := step wire (BankDomainStage.base wire cnt a) (by omega) f
  obtain ⟨one,room⟩ := h.calls.one t u db auth r.domain
  have dstage := next wire base (by omega : 3 < xs.length) (by decide) (by decide)
    a d one (by decide : (82:Ptr).toNat ≤ 10240)
  obtain ⟨mark,read,_⟩ := BankDomainSearch.read (by omega) r.signer
  have signer := BankDomainMeta.original wire dstage (by omega : 4 < xs.length)
    (.inr (by decide)) mark
  have vst := step wire dstage (by omega) read
  have second := r.token
  rw [vault,Create.vaultAccount,bind_ok_iff,OwnerContext.one] at second
  obtain ⟨afterFresh,fv,rest⟩ := second
  obtain ⟨token,eq⟩ := BankDomainMeta.required wire vst cnt (by omega : 5 < xs.length)
    (by decide) a fv
  subst afterFresh
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨afterMint,mint,rest⟩ := rest
  obtain ⟨m,eqMint⟩ := (requireNonDup_ok_iff ..).mp mint
  subst afterMint
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,program,_⟩ := rest
  obtain ⟨k,_⟩ := (requireNonDup_ok_iff ..).mp program
  have call := (h.calls.two t u v w db ab vb auth r.domain r.signer r.token).1
  have wst := next wire vst (by omega : 5 < xs.length) (by decide) (by decide)
    a token.1.dst call (by decide : (165:Ptr).toNat ≤ 10240)
  have last := r.cash
  rw [ledger,Create.cashAccount,bind_ok_iff,OwnerContext.one] at last
  obtain ⟨_,fc,_⟩ := last
  exact ⟨fits,BankDescriptor.passed wire (by omega) (initial s) cfg,
    BankDomainMeta.original wire vst (by omega) (.inl rfl) m,
    ⟨⟨a,d,y⟩,zero⟩,signer,token,(BankDomainMeta.required wire wst cnt (by omega) (by decide) a fc).1,
    BankDomainMeta.original wire vst (by omega) (.inr (by decide)) k⟩

end Program.BankDomainRequired
