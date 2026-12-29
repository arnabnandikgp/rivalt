import BankDomainPlace

namespace Program.BankDomainRead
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
open BankDomainMap BankDomainPlace BankDomainServices

theorem kept (space : Places s x) (f : Preserved s u w z x) : CreateDomainWrite.Kept u w z x := by
  have d := space.dData
  have v := space.vData
  have de := space.dEnd
  have ve := space.vEnd
  have limit := x.l.toNat_lt
  refine ⟨congrArg UInt64.toNat (BankFrame.word f.domain (by omega) 72 (by decide)),
    congrArg UInt64.toNat (BankFrame.word f.token (by omega) 72 (by decide)),?_,?_⟩
  · intro bs sz im
    apply BankFundMeta.keep im
    intro q l r
    exact f.domain q (by omega) (by omega)
  · intro bs sz im
    apply BankFundMeta.keep im
    intro q l r
    exact f.token q (by omega) (by omega)

theorem fields {m d r : Raw} {id : UInt16}
    (space : Places s x) (f : Preserved s u w z x)
    (mint : BytesAt s (AccountView.dataPtr x.mint) m.data) (sz : m.data.length = 82)
    (mk : BytesAt s (AccountView.keyPtr x.mint) (asBytes m.account.key))
    (dk : BytesAt s (AccountView.keyPtr x.d) (asBytes d.account.key))
    (vk : BytesAt s (AccountView.keyPtr x.v) (asBytes r.account.key))
    (data : BytesAt s x.msg (ix id)) :
    CreateDomainWrite.Readback z x m d r id := by
  have fit := data.fits
  rw [show (ix id).length = 10 by simp [ix,tag,Wire.width]] at fit
  have add : (x.msg+8).toNat = x.msg.toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have part : BytesAt s (x.msg+8) (encode 2 id.toNat) :=
    FundChunk.part data 8 2 (by simp [ix,tag,Wire.width])
  obtain ⟨a,b,c,l,k,o,p,dd,de,y,vo,vc,vd,ve,_,lo,lc,ld,le⟩ := space
  refine ⟨BankFundMeta.keep mint ?_,BankFundMeta.keep part ?_,BankFundMeta.keep mk ?_,
    BankFundMeta.keep dk ?_,BankFundMeta.keep vk ?_,by omega,by omega,by omega,by omega,
    by omega,by omega,by omega,by omega,by omega⟩
  all_goals
    intro q low high
    simp only [asBytes,Wire.width,sz] at high
    exact f.other q (by omega) (by unfold Free inSpanNat;exact ⟨by omega,by omega,by omega,by omega⟩)

theorem readback (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
    (auth : root (layout p xs len) s = .ok () t)
    (op : Trace t u v w z (layout p xs len) db ab vb lb) :
    let x := layout p xs len
    let a := row s p xs
    CreateDomainWrite.Kept u w z x ∧
      CreateDomainWrite.Readback z x (a 2) (a 3) (a 5) (number s p xs len) := by
  have cnt : xs.length = 9 := sh.fits.1
  have tab := table h sh
  have space := places tab cnt
  have f := BankDomainPlace.preserved space h.calls (Nat.le_trans (by decide) h.room) auth op
  have sz := (CreateDomainFlow.paid (mapping h sh auth) op).1.2.2.2.1.2.2.2
  have m := slot tab (by omega : 2 < xs.length)
  exact ⟨kept space f,fields space f m.data sz m.info.address.bytes
    (slot tab (by omega : 3 < xs.length)).info.address.bytes
    (slot tab (by omega : 5 < xs.length)).info.address.bytes
    (BankCreateTerms.payload h.bank.wire h.bank.selector sh.fits)⟩

end Program.BankDomainRead
