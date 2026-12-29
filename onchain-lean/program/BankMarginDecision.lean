import BankMarginRead

namespace Program.BankMarginDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved
open CreateMargin (payer domainPtr dst system)
variable {w post : SvmState} {b : UInt8}
open BankMarginStart BankMarginRead BankWire
open CreateMarginRead BankSetupLedger

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateMarginEntry.Allowed s p xs e (a 0) (a 1) (a 2) (a 3)
      (number s p xs len) (mode s p xs len)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let out := BankRegWrite.image s post p xs 2 1698
  Creation.dispatch e (args s p xs len) (records s p xs) = some [a 0,a 1,out,a 3] ∧
  BankCreateImage.Image s post p xs 2 1698 e.runtime.clearing out.data ∧
  CreateMarginEntry.Empty out ∧ out.account.key = (a 2).account.key ∧
  out.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - cost s 1698 ∧
  funds post (dst p xs) = cost s 1698 ∧
  funds post (payer p xs) + funds post (dst p xs) = cash xs 0

theorem rows (s : SvmState) (p : Ptr) (n : xs.length = 4) :
    records s p xs = [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3] := by
  rw [records,n]
  rfl

variable (h : Context s p xs len e keys)
include h

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankMarginRead.required h ok
  have tab := table h sh
  have cnt : xs.length = 4 := sh.1.1.1
  have link := mapping h sh.1
  rw [route h.bank.wire h.bank.selector sh.1.1] at ok
  obtain ⟨b,w,op,last⟩ := (CreateMargin.run link.input (domainPtr p xs)
    (OwnerPair.message p xs) post).mp ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation link op
  have done := finish (readback h sh op) alloc b
  obtain ⟨valid,small⟩ := done.2 post last
  obtain ⟨t,step,debit,credit,u,guard,save⟩ := done.1 ⟨valid,small⟩
  rw [step] at last
  cases last
  let a := row s p xs
  let id := number s p xs len
  let m := mode s p xs len
  let out := CreateMargin.initialized e (a 0) (a 1) (a 2) id m b
  have init : Creation.margin e (a 0) (a 1) (a 2) id m = some out :=
    Creation.newMargin.mpr ⟨small,ready.2.2.1,ready.2.1,ready.2.2.2.2.2,ready.2.2.2.2.1,b,addr,rfl⟩
  have dispatch := (CreateMargin.host e (a 0) (a 1) (a 2) (a 3) out id m).mpr ⟨valid,ready,small,init⟩
  have empty := Creation.zeroMargin init
  have store : BankRegWrite.Store w post (accPtr p xs 1) (dst p xs) 0 out.data [] := by
    refine ⟨save.data,fun k high _ no => (save.frame k no).trans (guard.keep k high),?_⟩
    rw [OwnerTriple.noneLogged]
    exact congrArg (fun v => v.2.2.1) (save.quiet.trans guard.trace)
  have frame := (h.frame sh.1 b w op).1
  have full := BankCreateImage.single tab (by omega : 2 < xs.length)
    (initial s) frame store empty.1 alloc
  have bal : funds s (payer p xs) = cash xs 0 :=
    congrArg UInt64.toNat (slot tab (by omega : 0 < xs.length)).balance
  have pay := debit.trans alloc.debit
  have costEq := credit.trans alloc.credit
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),paid,out,dispatch⟩,?_⟩
  have eq : BankRegWrite.image s post p xs 2 1698 = out := full.2.2.2
  unfold Output
  dsimp only
  rw [eq,canonical h.bank.selector sh.1.1,rows s p cnt]
  refine ⟨dispatch,full,empty,rfl,rfl,?_,costEq,?_⟩
  · rw [pay,bal]
  · rw [pay,costEq,Nat.sub_add_cancel paid,bal]

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,enough,out,dispatch⟩
    have link := mapping h sh.1
    obtain ⟨valid,ready,small,init⟩ := (CreateMargin.host ..).mp dispatch
    obtain ⟨_,_,_,_,_,b,addr,_⟩ := Creation.newMargin.mp init
    obtain ⟨w,op⟩ := (CreateSingle.admissible link (b := b)).mpr ⟨ready,addr,enough⟩
    have alloc := (CreateSingle.allocation link op).2
    obtain ⟨post,step,_⟩ := (finish (readback h sh op) alloc b).1 ⟨valid,small⟩
    rw [route h.bank.wire h.bank.selector sh.1.1]
    exact ⟨post,(CreateMargin.run link.input (domainPtr p xs)
      (OwnerPair.message p xs) post).mpr ⟨b,w,op,step⟩⟩

end Program.BankMarginDecision
