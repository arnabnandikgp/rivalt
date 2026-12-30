import BankListingPlace

namespace Program.BankListingRead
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
open BankListingStart BankSetupLedger
open BankListingMap
open BankListingPlace

variable (h : Context s p xs len e keys) (sh : Shape xs (receiver s p xs len) len)
include h sh
variable (auth : root p xs len s = .ok () t)
    (one : first t v p xs len mb) (two : second t v w p xs len sb)
include auth one two


theorem terms :
    BytesAt w (OwnerPair.message p xs+8)
      (CreateListGate.payload (number s p xs len) (cross s p xs len)) := by
  have tab := table h sh
  have pos := places tab sh.fits.1
  have ix : BytesAt s (OwnerPair.message p xs)
      (CreateListHost.ix (number s p xs len) (cross s p xs len)) :=
    BankCreateTerms.payload h.bank.wire h.bank.selector sh.fits
  have fit := ix.fits
  rw [show (CreateListHost.ix (number s p xs len) (cross s p xs len)).length = 13 by
    simp [CreateListHost.ix,CreateListHost.tag,CreateListGate.payload,Wire.width]] at fit
  have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have data : BytesAt s (OwnerPair.message p xs+8)
      (CreateListGate.payload (number s p xs len) (cross s p xs len)) := by
    have part := FundChunk.part ix 8 5 (by
      simp [CreateListHost.ix,CreateListHost.tag,CreateListGate.payload,Wire.width])
    exact part
  obtain ⟨a,d,k,l,_,o,_,m,r,y,_,z,endAt⟩ := pos
  apply BankFundMeta.keep data
  intro x lo _
  exact retained h sh auth one two x (by omega)
    (by unfold BankListingPlace.Outside inSpanNat;exact ⟨by omega,by omega,by omega⟩)

theorem readback :
    funds w (marketPtr p xs) = funds v (marketPtr p xs) ∧
    CreateListWrite.Readback w (payer p xs) (domainPtr p xs) (marketPtr p xs) (statePtr p xs)
      (OwnerPair.message p xs) (row s p xs 2) (row s p xs 3)
      (number s p xs len) (cross s p xs len) := by
  have tab := table h sh
  have cnt : xs.length = 6 := sh.fits.1
  have alloc := (CreateSingle.allocation (mapping h sh auth).market one).2
  have same := marketSame h sh auth one two
  have dom := slot tab (by omega : 2 < xs.length)
  have mk := slot tab (by omega : 3 < xs.length)
  have sz : (row s p xs 2).data.length = 82 := BankTable.size.trans sh.parent.domain.width
  obtain ⟨payLow,domLo,dk,finish,mkKey,mo,mc,md,last,so,sc,sd,tail⟩ := places tab cnt
  have lim := (statePtr p xs).toNat_lt
  have above := (BankLayout.instruction tab.wire tab.below).2.1.fits
  have wide : 13 ≤ len.toNat := sh.fits.2
  have size : (BankWire.message s p xs len).length = len.toNat := BankWire.length ..
  have add : (OwnerPair.message p xs+8).toNat = (OwnerPair.message p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  refine ⟨congrArg UInt64.toNat (BankFrame.word same (by omega) 72 (by decide)),
    early h sh auth one two dom.data ?_ ?_,sz,BankFundMeta.keep alloc.zero ?_,
    early h sh auth one two dom.info.address.bytes domLo ?_,
    early h sh auth one two mk.info.address.bytes ?_ ?_,terms h sh auth one two,
    by omega,dk,by omega,by omega,by omega,by omega,by omega,by omega⟩
  · change _ ≤ (AccountView.dataPtr (domainPtr p xs)).toNat
    omega
  · change (AccountView.dataPtr (domainPtr p xs)).toNat + (row s p xs 2).data.length ≤ _
    omega
  · change BankFrame.same v w (AccountView.dataPtr (marketPtr p xs)) 83
    intro x left right
    exact same x (by omega) (by omega)
  · rw [asBytes,Wire.width]
    change (AccountView.keyPtr (domainPtr p xs)).toNat + 32 ≤ _
    omega
  · change _ ≤ (AccountView.keyPtr (marketPtr p xs)).toNat
    omega
  · rw [asBytes,Wire.width]
    change (AccountView.keyPtr (marketPtr p xs)).toNat + 32 ≤ _
    omega

end Program.BankListingRead
