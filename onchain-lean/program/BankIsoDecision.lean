import BankIsoImage

namespace Program.BankIsoDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateIso (payer marginPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankIsoStart BankSetupLedger
open BankIsoShape BankIsoRead

open BankIsoImage (updated)

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateIsoEntry.Allowed s p xs e (a 0) (a 1) (a 2) (a 3) (a 4) (sub s p xs len)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let out := BankRegWrite.image s post p xs 3 157
  let par := updated s post p xs
  Creation.dispatch e (args s p xs len) (records s p xs) = some [a 0,par,a 2,out,a 4] ∧
  BankRegWrite.Only s post p xs 3 157 1698 ∧ post.logs = s.logs ∧
  post.readU64 (dst p xs+ABI.accDataLenOffset) = 157 ∧
  out.data.length = 157 ∧ out.account.key = (a 3).account.key ∧
  out.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - cost s 157 ∧
  funds post (dst p xs) = cost s 157 ∧
  funds post (payer p xs) + funds post (dst p xs) = cash xs 0 ∧
  Wire.read (a 1).data 99 2 + 1 < 65536 ∧
  ∃ rev : UInt64, rev.toNat = (word (a 1) 101).toNat+1 ∧
    par = CreateIsoParent.parent (a 1) rev

variable (h : Context s p xs len e keys)
include h

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankIsoShape.required h ok
  have tab := table h sh
  have cnt : xs.length = 5 := sh.start.fits.1
  have idx : 3 < xs.length := by omega
  obtain ⟨b,w,op,last⟩ := (parsed h sh.start post).mp ok
  obtain ⟨⟨ready,addr,paid⟩,alloc⟩ := CreateSingle.allocation (mapping h sh.start) op
  let a := row s p xs
  obtain ⟨rev,good,saved⟩ := CreateIsoWrite.committed (readback h sh op)
    (CreateIsoEntry.signed ready.1) alloc.zero (a 3) last
  let out := CreateIso.initialized e (a 1) (a 2) (a 3) (sub s p xs len) b
  let par := CreateIsoParent.parent (a 1) rev
  have dispatch := (CreateIso.host e (a 0) (a 1) (a 2) (a 3) (a 4) par out
    (sub s p xs len)).mpr ⟨ready,b,rev,addr,good,rfl,rfl⟩
  have sz : (a 2).data.length = 83 := BankTable.size.trans sh.market.width
  have width : out.data.length = 157 := by
    simp [out,CreateIso.initialized,CreateIsoStore.record,field,sz,asBytes,Wire.width,Creation.zeros]
  have length : par.data.length = 1698 :=
    BankIsoImage.size (BankTable.size.trans sh.margin.width) rev
  obtain ⟨save,bytes⟩ := BankIsoImage.store saved length
  have parEq : updated s post p xs = par := by
    rw [updated,bytes]
    rfl
  have call := (h.frame sh.start b w op).1
  obtain ⟨keep,logs⟩ := BankRegWrite.frame tab idx (initial s) call save width
  rw [OwnerTriple.noneLogged] at logs
  obtain ⟨record,eq⟩ := BankIsoImage.header (e := e) tab idx (initial s) call save width
    (by decide) (by decide) alloc
  have same : BankRegWrite.image s post p xs 3 157 = out := eq
  have debit := saved.1.trans alloc.debit
  have credit := saved.2.1.trans alloc.credit
  have cashEq := preserved h.bank.wire (by omega) sh.start.fresh.1.payer (initial s)
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),paid,par,out,dispatch⟩,?_⟩
  unfold Output
  dsimp only
  rw [same,parEq,BankSignDecision.rows s p cnt]
  refine ⟨?_,keep,logs,record,width,rfl,rfl,?_,credit,?_,good.2.1,rev,Transfer.next_iff.mp good.2.2,rfl⟩
  · rw [canonical h.bank.selector sh.start.fits]
    exact dispatch
  · rw [debit];exact congrArg (fun x => x-cost s 157) cashEq
  · rw [debit,credit,Nat.sub_add_cancel paid];exact cashEq

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,paid,par,out,dispatch⟩
    obtain ⟨ready,b,rev,addr,good,_,_⟩ := (CreateIso.host ..).mp dispatch
    have m := mapping h sh.start
    obtain ⟨w,op⟩ := (CreateSingle.admissible m (b := b)).mpr ⟨ready,addr,paid⟩
    have alloc := (CreateSingle.allocation m op).2
    obtain ⟨post,step⟩ := CreateIsoWrite.accepted (readback h sh op)
      (CreateIsoEntry.signed ready.1) alloc.zero (row s p xs 3) b good
    exact ⟨post,(parsed h sh.start post).mpr ⟨b,w,op,step⟩⟩

end Program.BankIsoDecision
