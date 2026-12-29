import BankRiskLayoutIssue

namespace Program.BankRiskLayoutDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open CreateLayout (payer cfg marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankRiskLayoutStart BankSetupLedger BankRiskLayoutRead
open CreateLayoutGuard

open BankRiskLayoutIssue

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  let bs := args s p xs len
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateLayoutEntry.Allowed s p xs e (a 0) (a 1) (a 2) (a 3) (a 4)
      (tick bs) (cap bs) (shards bs)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let out := BankRegWrite.image s post p xs 3 64
  let bs := args s p xs len
  Creation.dispatch e bs (records s p xs) = some [a 0,a 1,a 2,out,a 4] ∧
  BankCreateImage.Image s post p xs 3 64 e.runtime.clearing out.data ∧
  out.data.length = 64 ∧ out.account.key = (a 3).account.key ∧
  out.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - cost s 64 ∧
  funds post (dst p xs) = cost s 64 ∧
  funds post (payer p xs) + funds post (dst p xs) = cash xs 0 ∧
  CreateLayoutStore.limits (tick bs) (shards bs) (cap bs) ∧
  ∃ k : Nat, k ≤ 5 ∧ (shards bs).toNat = 2^k

variable (h : Context s p xs len e keys)
include h

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankRiskLayoutStart.required h ok
  have tab := table h sh
  have cnt : xs.length = 5 := sh.fits.1
  have idx : 3 < xs.length := by omega
  obtain ⟨u,b,w,auth,op,last⟩ := (parsed h sh post).mp ok
  obtain ⟨proto,mk,ready,addr,paid⟩ := (admitted h sh b).mp ⟨u,w,auth,op⟩
  have alloc := (CreateSingle.allocation (mapping h sh auth) op).2
  have done := finished h sh auth op
  let bs := args s p xs len
  have valid : CreateLayoutStore.limits (tick bs) (shards bs) (cap bs) := by
    apply Classical.byContradiction
    intro no
    rw [done.1 no] at last
    contradiction
  obtain ⟨v,step,save⟩ := done.2 valid
  rw [step] at last
  cases last
  let a := row s p xs
  let out := CreateLayout.initialized e (a 2) (a 3) (tick bs) (shards bs) (cap bs) b
  have dispatch := (CreateLayout.host e (a 0) (a 1) (a 2) (a 3) (a 4) out
    (tick bs) (cap bs) (shards bs)).mpr ⟨ready,proto,mk,valid,b,addr,rfl⟩
  have sz : (a 2).data.length = 83 := BankTable.size.trans sh.market.width
  have size : out.data.length = 64 := by
    simp [out,CreateLayout.initialized,CreateLayoutStore.record,field,sz,CreateLayoutStore.size]
  have full := BankCreateImage.single tab idx (frame h auth).1
    (h.frame sh u b w auth op) (BankRegWrite.single save) size alloc
  have debit := (CreateSettle.unchanged save _ (before tab (Nat.zero_le 3) idx)).trans alloc.debit
  have credit := (CreateSettle.unchanged save _ (before tab (Nat.le_refl 3) idx)).trans alloc.credit
  have cashEq := preserved h.bank.wire (by omega) sh.fresh.1.payer (initial s)
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),paid,out,dispatch⟩,?_⟩
  have eq : BankRegWrite.image s post p xs 3 64 = out := full.2.2.2
  unfold Output
  dsimp only
  rw [eq,BankSignDecision.rows s p cnt]
  refine ⟨?_,full,size,rfl,rfl,?_,credit,?_,valid,(Creation.layoutSizing _).mp valid.2.2.1⟩
  · rw [canonical h.bank.selector sh.fits]
    exact dispatch
  · rw [debit];exact congrArg (fun x => x-cost s 64) cashEq
  · rw [debit,credit,Nat.sub_add_cancel paid];exact cashEq

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,enough,out,dispatch⟩
    obtain ⟨ready,proto,mk,valid,b,addr,_⟩ := (CreateLayout.host ..).mp dispatch
    obtain ⟨u,w,auth,op⟩ := (admitted h sh b).mpr ⟨proto,mk,ready,addr,enough⟩
    obtain ⟨post,step,_⟩ := (finished h sh auth op).2 valid
    exact ⟨post,(parsed h sh post).mpr ⟨u,b,w,auth,op,step⟩⟩

end Program.BankRiskLayoutDecision
