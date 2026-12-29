import BankDomainImage

namespace Program.BankDomainDecision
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
open BankDomainRead BankSetupLedger
open CreateDomainFlow (paid funded)
open CreateDomainStore (config)

theorem rows (s : SvmState) (p : Ptr) (n : xs.length = 9) :
    let a := row s p xs
    records s p xs = [a 0,a 1,a 2,a 3,a 4,a 5,a 6,a 7,a 8] := by
  rw [records,n]
  rfl

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateDomainEntry.Allowed s (layout p xs len) e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5)
      (a 6) (a 7) (a 8) (number s p xs len)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let x := layout p xs len
  let d := BankRegWrite.image s post p xs 3 82
  let v := BankRegWrite.image s post p xs 5 165
  let l := BankRegWrite.image s post p xs 6 76
  Creation.dispatch e (args s p xs len) (records s p xs) = some [a 0,a 1,a 2,d,a 4,v,l,a 7,a 8] ∧
  BankDomainImage.Image s post p xs len e d.data v.data l.data ∧
  d.data.length = 82 ∧ d.account.key = (a 3).account.key ∧ d.account.program = e.runtime.clearing ∧
  v.data.length = 165 ∧ v.account.key = (a 5).account.key ∧ v.account.program = e.runtime.token ∧
  l.data.length = 76 ∧ l.account.key = (a 6).account.key ∧ l.account.program = e.runtime.clearing ∧
  funds post x.g = cash xs 0 - total s ∧
  funds post x.d = cost s 82 ∧ funds post x.v = cost s 165 ∧ funds post x.l = cost s 76 ∧
  funds post x.g + funds post x.d + funds post x.v + funds post x.l = cash xs 0 ∧
  v.data = physical (a 2).account.key (a 4).account.key ∧ CreateDomainEntry.EmptyShard v.data l.data

variable (h : Context s p xs len e keys)
include h

theorem balance (sh : Shape xs (receiver s p xs len) len)
    (auth : root (layout p xs len) s = .ok () t) :
    let x := layout p xs len
    funds t x.g = funds s x.g ∧ funds s x.g = cash xs 0 ∧ t.rent = s.rent := by
  have idx : 0 < xs.length := by have cnt : xs.length = 9 := sh.fits.1;omega
  have a := BankCreationAccess.preserved h.bank.wire idx sh.domain.1.payer (initial s)
  exact ⟨(BankCreationAccess.preserved h.bank.wire idx sh.domain.1.payer (frame h sh auth)).trans a.symm,
    a,(BankCreationParent.protocol (Nat.le_trans (by decide) h.room) auth).2.2⟩

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankDomainRequired.required h ok
  obtain ⟨t,db,u,ab,v,vb,w,lb,z,auth,op,last⟩ := (parsed h sh.fits post).mp ok
  have admin := (CreateLayoutGuard.protocol (link h sh)).iff.mp ⟨t,auth⟩
  obtain ⟨⟨rd,rp,rl,tok,addr,budget⟩,alloc⟩ := paid (mapping h sh auth) op
  obtain ⟨keep,links⟩ := readback h sh auth op
  obtain ⟨invalid,other,done⟩ := CreateDomainWrite.finish links tok.2.2.2 keep alloc db ab lb
  let a := row s p xs
  let id := number s p xs len
  have good : CreateDomainGate.allowed (a 2) := by
    apply Classical.byContradiction
    intro bad
    rw [invalid bad] at last
    contradiction
  have valid : id = 0 := by
    apply Classical.byContradiction
    intro bad
    rw [other good bad] at last
    contradiction
  obtain ⟨out,step,saved⟩ := done good valid
  rw [step] at last
  cases last
  obtain ⟨bal,initialCash,rent⟩ := balance h sh auth
  have schedule (n : Ptr) : cost t n = cost s n := by unfold cost;rw [rent]
  have price : total t = total s := by unfold total;rw [schedule,schedule,schedule]
  have g := saved.payer.trans alloc.debit
  rw [price,bal] at budget g
  have cd := saved.domain.trans (keep.domain.trans (alloc.domain.credit.trans (schedule 82)))
  have cv := saved.vault.trans (keep.vault.trans (alloc.vaultCredit.trans (schedule 165)))
  have cl := saved.ledger.trans (alloc.ledger.credit.trans (schedule 76))
  let d := initialized e.runtime.clearing (a 3) (config (a 2).account.key (a 5).account.key db vb ab)
  let vaultOut := initialized e.runtime.token (a 5) (physical (a 2).account.key (a 4).account.key)
  let ledgerOut := initialized e.runtime.clearing (a 6) (CreateDomainStore.cash (a 3).account.key lb)
  have dispatch := (host e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) (a 6) (a 7) (a 8)
    d vaultOut ledgerOut id).mpr ⟨admin,rd,rp,rl,tok,good,valid,db,ab,vb,lb,addr,rfl,rfl,rfl⟩
  have dx : d.data.length = 82 := by simp [d,initialized,config,asBytes,Wire.width,Creation.zeros]
  have vx : vaultOut.data.length = 165 := by simp [vaultOut,initialized,physical,asBytes,Wire.width,Creation.zeros]
  have lx : ledgerOut.data.length = 76 := by
    simp [ledgerOut,initialized,CreateDomainStore.cash,asBytes,Wire.width,Creation.zeros]
  have full := BankDomainImage.result h sh auth op saved dx vx lx
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),budget,d,vaultOut,ledgerOut,dispatch⟩,?_⟩
  unfold Output
  dsimp only
  rw [full.domain,full.token,full.ledger,rows s p sh.fits.1]
  refine ⟨?_,full,dx,rfl,rfl,vx,rfl,rfl,lx,rfl,rfl,?_,cd,cv,cl,?_,rfl,CreateDomainEntry.initial ..⟩
  · rw [canonical h.bank.selector sh.fits]
    exact dispatch
  · rw [g,initialCash]
  · rw [g,cd,cv,cl,← initialCash]
    unfold total at budget ⊢
    omega

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,can,dom,token,ledger,call⟩
    obtain ⟨admin,rd,rp,rl,tok,good,valid,db,ab,vb,lb,addr,_⟩ := (host ..).mp call
    obtain ⟨t,auth⟩ := (CreateLayoutGuard.protocol (link h sh)).iff.mpr admin
    obtain ⟨bal,_,rent⟩ := balance h sh auth
    have budget : total t ≤ funds t (layout p xs len).g := by
      unfold total cost
      rw [rent,bal]
      exact can
    have ctx := mapping h sh auth
    obtain ⟨u,v,w,z,op⟩ := funded (db := db) (ab := ab) (vb := vb) (lb := lb)
      ctx good ⟨rd,rp,rl,tok,addr,budget⟩
    obtain ⟨keep,links⟩ := readback h sh auth op
    obtain ⟨post,last,_⟩ :=
      (CreateDomainWrite.finish links tok.2.2.2 keep (paid ctx op).2 db ab lb).2.2 good valid
    exact ⟨post,(parsed h sh.fits post).mpr ⟨t,db,u,ab,v,vb,w,lb,z,auth,op,last⟩⟩

end Program.BankDomainDecision
