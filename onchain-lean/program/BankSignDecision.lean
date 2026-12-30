import BankSignRead

namespace Program.BankSignDecision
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
open BankSignStart BankSetupLedger BankSignRead

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateSigning.Allowed s p xs e (a 0) (a 1) (a 2) (a 3) (a 4) (chain s p xs len)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let out := BankRegWrite.image s post p xs 3 76
  Creation.dispatch e (args s p xs len) (records s p xs) = some [a 0,a 1,a 2,out,a 4] ∧
  BankCreateImage.Image s post p xs 3 76 e.runtime.clearing out.data ∧
  out.data.length = 76 ∧ out.account.key = (a 3).account.key ∧
  out.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - cost s 76 ∧
  funds post (dst p xs) = cost s 76 ∧
  funds post (payer p xs) + funds post (dst p xs) = cash xs 0

theorem rows (s : SvmState) (p : Ptr) (n : xs.length = 5) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4] := by
  rw [records,n]
  rfl

variable (h : Context s p xs len e keys)
include h

theorem same (sh : Shape xs (receiver s p xs len) len)
    (auth : root p xs len s = .ok () t) :
    funds t (payer p xs) = funds s (payer p xs) ∧ cost t 76 = cost s 76 := by
  have cnt : xs.length = 5 := sh.fits.1
  have first : 0 < xs.length := by omega
  refine ⟨(preserved h.bank.wire first sh.parent.first (frame h sh auth)).trans
    (preserved h.bank.wire first sh.parent.first (initial s)).symm,?_⟩
  unfold cost
  rw [BankSetupRent.authority auth]

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankSignStart.required h ok
  have tab := table h sh
  have cnt : xs.length = 5 := sh.fits.1
  have idx : 3 < xs.length := by omega
  rw [route h.bank.wire h.bank.selector sh.fits] at ok
  simp only [body,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨t,auth,issue⟩ := ok
  have link := mapping h sh auth
  obtain ⟨b,w,op,last⟩ := (CreateSign.run link.input (domainPtr p xs)
    (OwnerPair.message p xs) post).mp issue
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation link op
  obtain ⟨bal,rent⟩ := same h sh auth
  rw [bal,rent] at paid alloc
  have done := CreateSign.finish (readback h sh auth op) alloc.zero b
  have nz : chain s p xs len ≠ 0 := by
    intro no
    rw [done.1 no] at last
    contradiction
  obtain ⟨v,step,save⟩ := done.2 nz
  rw [step] at last
  cases last
  let a := row s p xs
  let out := CreateSign.initialized e (a 2) (a 3) (chain s p xs len) b
  have valid := (GovernRoot.authority (BankSignRead.link h sh)).iff.mp ⟨t,auth⟩
  have dispatch := (CreateSign.host e (a 0) (a 1) (a 2) (a 3) (a 4) out
    (chain s p xs len)).mpr ⟨valid,ready,nz,b,addr,rfl⟩
  have full := BankCreateImage.single tab idx (frame h sh auth)
    (h.frame sh t b w auth op) (BankRegWrite.single save)
    (by simp [CreateSignStore.record,asBytes,Wire.width]) alloc
  have debit := (CreateSettle.unchanged save _ (before tab (Nat.zero_le 3) idx)).trans alloc.debit
  have credit := (CreateSettle.unchanged save _ (before tab (Nat.le_refl 3) idx)).trans alloc.credit
  have cashEq := preserved h.bank.wire (by omega) sh.parent.first (initial s)
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),paid,out,dispatch⟩,?_⟩
  have eq : BankRegWrite.image s post p xs 3 76 = out := full.2.2.2
  unfold Output
  dsimp only
  rw [eq,canonical h.bank.selector sh.fits,rows s p cnt]
  refine ⟨dispatch,full,?_,rfl,rfl,?_,credit,?_⟩
  · simp [out,CreateSign.initialized,CreateSignStore.record,asBytes,Wire.width]
  · rw [debit];exact congrArg (fun x => x-cost s 76) cashEq
  · rw [debit,credit,Nat.sub_add_cancel paid];exact cashEq

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,enough,out,dispatch⟩
    obtain ⟨valid,ready,nz,b,addr,_⟩ := (CreateSign.host ..).mp dispatch
    obtain ⟨t,auth⟩ := (GovernRoot.authority (link h sh)).iff.mpr valid
    have m := mapping h sh auth
    obtain ⟨bal,price⟩ := same h sh auth
    rw [← bal,← price] at enough
    obtain ⟨w,op⟩ := (CreateSingle.admissible m (b := b)).mpr ⟨ready,addr,enough⟩
    have alloc := (CreateSingle.allocation m op).2
    obtain ⟨post,step,_⟩ := (CreateSign.finish (readback h sh auth op) alloc.zero b).2 nz
    rw [route h.bank.wire h.bank.selector sh.fits]
    refine ⟨post,?_⟩
    simp only [body,bind_ok_iff,OwnerContext.one]
    exact ⟨t,auth,(CreateSign.run m.input _ _ _).mpr ⟨b,w,op,step⟩⟩

end Program.BankSignDecision
