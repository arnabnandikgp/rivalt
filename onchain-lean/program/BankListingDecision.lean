import BankListingImage

namespace Program.BankListingDecision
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
open BankListingRead CreateListGate CreateListStore CreateListHost
open CreateListBank (costBoth paid fundedBoth)

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateListEntry.Allowed s p xs e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5)
      (number s p xs len) (cross s p xs len)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let dom := BankListingImage.changed s post p xs
  let m := BankRegWrite.image s post p xs 3 83
  let r := BankRegWrite.image s post p xs 4 51
  Creation.dispatch e (args s p xs len) (records s p xs) = some [a 0,a 1,dom,m,r,a 5] ∧
  BankListingImage.Image s post p xs e dom.data m.data r.data ∧
  m.data.length = 83 ∧ m.account.key = (a 3).account.key ∧ m.account.program = e.runtime.clearing ∧
  r.data.length = 51 ∧ r.account.key = (a 4).account.key ∧ r.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - costBoth s ∧
  funds post (marketPtr p xs) = cost s 83 ∧ funds post (statePtr p xs) = cost s 51 ∧
  funds post (payer p xs) + funds post (marketPtr p xs) + funds post (statePtr p xs) = cash xs 0 ∧
  Wire.read dom.data 78 4 = (number s p xs len).toNat + 1

variable (h : Context s p xs len e keys)
include h

theorem parsed (sh : Shape xs (receiver s p xs len) len) (post : SvmState) :
    CreateWire.entry p s = .ok () post ↔
      ∃ t, root p xs len s = .ok () t ∧ (row s p xs 2).account.writable ∧
        ∃ mb v sb w, first t v p xs len mb ∧ second t v w p xs len sb ∧
          CreateList.complete (domainPtr p xs) (marketPtr p xs) (statePtr p xs)
            (OwnerPair.message p xs) mb sb w = .ok () post := by
  rw [route h.bank.wire h.bank.selector sh.fits]
  simp only [body,bind_ok_iff,OwnerContext.one]
  have next (t : SvmState) (ok : root p xs len s = .ok () t) :=
    CreateList.run (mapping h sh ok)
      (after (link h sh).domainImage (frame h sh ok)).writable post
  exact exists_congr fun t => and_congr_right fun ok => next t ok

theorem balance (sh : Shape xs (receiver s p xs len) len)
    (auth : root p xs len s = .ok () t) :
    funds t (payer p xs) = funds s (payer p xs) ∧ funds s (payer p xs) = cash xs 0 := by
  have idx : 0 < xs.length := by have cnt : xs.length = 6 := sh.fits.1;omega
  have a := preserved h.bank.wire idx sh.parent.first (initial s)
  exact ⟨(preserved h.bank.wire idx sh.parent.first (frame h sh auth)).trans a.symm,a⟩

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankListingStart.required h ok
  obtain ⟨t,auth,wr,mb,v,sb,w,one,two,last⟩ := (parsed h sh post).mp ok
  have admin := (GovernRoot.authority (link h sh)).iff.mp ⟨t,auth⟩
  obtain ⟨⟨ra,rr,ma,rs,can⟩,allocM,allocS,debit⟩ := paid (mapping h sh auth) one two
  have schedule (n : Ptr) : cost t n = cost s n := by unfold cost;rw [BankSetupRent.authority auth]
  have total : costBoth t = costBoth s := by unfold costBoth;rw [schedule,schedule]
  obtain ⟨bal,initialCash⟩ := balance h sh auth
  rw [total,bal] at can debit
  rw [schedule] at allocM allocS
  obtain ⟨same,keep⟩ := readback h sh auth one two
  obtain ⟨invalid,full,done⟩ := CreateListWrite.finish keep allocS.zero mb sb
  let a := row s p xs
  let id := number s p xs len
  let flag := cross s p xs len
  have good : CreateListGate.valid (a 2) id flag := by
    apply Classical.byContradiction
    intro bad
    rw [invalid bad] at last
    contradiction
  have fit : id.toNat+1 < 2^32 := by
    apply Classical.byContradiction
    intro bad
    rw [full good bad] at last
    contradiction
  obtain ⟨z,step,saved⟩ := done good fit
  rw [step] at last
  cases last
  have g := saved.payer.trans debit
  have m := saved.first.trans (same.trans allocM.credit)
  have st := saved.second.trans allocS.credit
  let dom := CreateListGate.change (a 2) id
  let out := initialized e (a 3) (marketData (a 2).account.key id flag mb)
  let state := initialized e (a 4) (stateData (a 3).account.key sb)
  have dispatch := (host e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) dom out state id flag).mpr
    ⟨admin,wr,ra,rr,good,fit,rfl,mb,sb,ma,rs,rfl,rfl⟩
  have dl : dom.data.length = 82 :=
    (overwrite (a 2).data (encode 4 (id.toNat+1)) 78
      (by rw [Wire.width];exact Nat.le_of_eq keep.size.symm)).1.trans keep.size
  have ml : out.data.length = 83 := by simp [out,initialized,marketData,asBytes,Wire.width,Creation.zeros]
  have sl : state.data.length = 51 := by simp [state,initialized,stateData,asBytes,Wire.width]
  have full := BankListingImage.result h sh auth one two saved dl ml sl
  have ⟨_,_,_,_,dx,mx,sx⟩ := full
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),can,dom,out,state,dispatch⟩,?_⟩
  unfold Output
  dsimp only
  rw [dx,mx,sx,BankGrantDecision.rows s p sh.fits.1]
  refine ⟨?_,full,ml,rfl,rfl,sl,rfl,rfl,?_,m,st,?_,(CreateListGate.written keep.domain keep.size fit).2.2⟩
  · rw [canonical h.bank.selector sh.fits]
    exact dispatch
  · rw [g,initialCash]
  · rw [g,m,st,Nat.add_assoc,Nat.sub_add_cancel can,initialCash]

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,can,dom,out,state,call⟩
    obtain ⟨admin,wr,ra,rr,good,fit,_,mb,sb,ma,rs,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (GovernRoot.authority (link h sh)).iff.mpr admin
    have budget : costBoth t ≤ funds t (payer p xs) := by
      unfold costBoth cost
      rw [BankSetupRent.authority auth,(balance h sh auth).1]
      exact can
    have ctx := mapping h sh auth
    obtain ⟨v,w,one,two⟩ := fundedBoth (mb := mb) (sb := sb) ctx ⟨ra,rr,ma,rs,budget⟩
    have alloc := (paid ctx one two).2.2.1
    have keep := (readback h sh auth one two).2
    obtain ⟨post,last,_⟩ := (CreateListWrite.finish keep alloc.zero mb sb).2.2 good fit
    exact ⟨post,(parsed h sh post).mpr ⟨t,auth,wr,mb,v,sb,w,one,two,last⟩⟩

end Program.BankListingDecision
