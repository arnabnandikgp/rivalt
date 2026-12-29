import BankGrantIssue

namespace Program.BankGrantDecision
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankTable BankAuthority BankSetupSpace CreateBank
open BankCreateWire BankCreateExtra BankCreateRoute
variable {xs : List SerializedAccSpec} {e : Env} {keys : Nat → Key} {i j : Nat}

open BankCreateTerms BankCreateFresh BankSetupMap BankObserved GovernInput
open BankMarginStart (BankInput)
open GovernRoute (root)
open CreateGrant (payer cfg domainPtr marketPtr dst system)
open BankCreationAccess
variable {w post : SvmState} {b : UInt8} {op : Op} {n : Ptr} {used : Nat}
open BankGrantStart BankGrantMap BankSetupLedger
open OwnerClock

open BankGrantRead BankGrantIssue

theorem afterClock {d parent : Ptr} {bs : Bytes}
    (f : OwnerScratch.Below w (stamp w) (buffer w))
    (save : StoreImage.Updated (stamp w) post (AccountView.dataPtr d) bs) :
    BankRegWrite.Store w post parent d 0 bs [] := by
  refine ⟨save.data,fun k high _ no => (save.frame k no).trans (f.keep k high),?_⟩
  rw [OwnerTriple.noneLogged]
  exact congrArg (fun v => v.2.2.1) save.quiet

theorem rows (s : SvmState) (p : Ptr) (n : xs.length = 6) :
    records s p xs =
      [row s p xs 0,row s p xs 1,row s p xs 2,row s p xs 3,row s p xs 4,row s p xs 5] := by
  rw [records,n]
  rfl

def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) :=
  let a := row s p xs
  let bs := args s p xs len
  Shape xs (receiver s p xs len) len ∧ BankAlias.Distinct keys xs.length ∧
    CreateGrantEntry.Allowed s p xs e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5)
      (role bs) (holder bs) (expiry bs)

def Output (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (e : Env) :=
  let a := row s p xs
  let out := BankRegWrite.image s post p xs 4 88
  let bs := args s p xs len
  Creation.dispatch e bs (records s p xs) = some [a 0,a 1,a 2,a 3,out,a 5] ∧
  BankCreateImage.Image s post p xs 4 88 e.runtime.clearing out.data ∧
  out.data.length = 88 ∧ out.account.key = (a 4).account.key ∧
  out.account.program = e.runtime.clearing ∧
  funds post (payer p xs) = cash xs 0 - cost s 88 ∧
  funds post (dst p xs) = cost s 88 ∧
  funds post (payer p xs) + funds post (dst p xs) = cash xs 0 ∧
  CreateGrantClock.eligible (role bs) (holder bs) (expiry bs) e.clock.time

variable (h : Context s p xs len e keys)
include h

theorem commit (ok : CreateWire.entry p s = .ok () post) :
    Request s p xs len e keys ∧ Output s post p xs len e := by
  have sh := BankGrantStart.required h ok
  have tab := table h sh
  have cnt : xs.length = 6 := sh.fits.1
  have idx : 4 < xs.length := by omega
  obtain ⟨t,u,b,w,auth,op,last⟩ := (parsed h sh post).mp ok
  obtain ⟨proto,mk,ready,addr,paid⟩ := (admitted h sh b).mp ⟨t,u,w,auth,op⟩
  have alloc := (CreateSingle.allocation (mapping h sh auth) op).2
  obtain ⟨bal,rent⟩ := same h sh auth.1
  rw [bal,rent] at alloc
  have done := finished h sh auth op
  let bs := args s p xs len
  have valid : CreateGrantClock.eligible (role bs) (holder bs) (expiry bs) e.clock.time := by
    apply Classical.byContradiction
    intro no
    rw [done.1 no] at last
    contradiction
  obtain ⟨v,step,save⟩ := done.2 valid
  rw [step] at last
  cases last
  let a := row s p xs
  let out := CreateGrant.initialized e (a 2) (a 3) (a 4) (role bs) (holder bs) (expiry bs) b
  have dispatch := (CreateGrant.host e (a 0) (a 1) (a 2) (a 3) (a 4) (a 5) out
    (role bs) (holder bs) (expiry bs)).mpr ⟨proto,mk,ready,valid,b,addr,rfl⟩
  have sz : (a 3).data.length = 83 := BankTable.size.trans sh.market.width
  have size : out.data.length = 88 := by
    simp [out,CreateGrant.initialized,CreateGrantStore.record,field,sz,asBytes,Wire.width]
  have keep := readback h sh auth op
  have clock := (CreateGrantClock.step keep.input).1
  have full := BankCreateImage.single tab idx (frame h sh auth)
    (h.frame sh t u b w auth op).call (afterClock clock save) size alloc
  have bound := Nat.le_of_lt (AccountView.dataPtr (dst p xs)).toNat_lt
  have g := before tab (Nat.zero_le 4) idx
  have d := before tab (Nat.le_refl 4) idx
  have debit := (CreateSettle.unchanged save _ g).trans
    ((CreateGrantClock.balance clock keep.gAbove (Nat.le_trans g bound)).trans alloc.debit)
  have credit := (CreateSettle.unchanged save _ d).trans
    ((CreateGrantClock.balance clock keep.dAbove (Nat.le_trans d bound)).trans alloc.credit)
  have cashEq := preserved h.bank.wire (by omega) sh.parent.first (initial s)
  refine ⟨⟨sh,(BankAlias.distinct h.bank.canonical).mp (unique sh),paid,out,dispatch⟩,?_⟩
  have eq : BankRegWrite.image s post p xs 4 88 = out := full.2.2.2
  unfold Output
  dsimp only
  rw [eq,rows s p cnt]
  refine ⟨?_,full,size,rfl,rfl,?_,credit,?_,valid⟩
  · rw [canonical h.bank.selector sh.fits]
    exact dispatch
  · rw [debit];exact congrArg (fun x => x-cost s 88) cashEq
  · rw [debit,credit,Nat.sub_add_cancel paid];exact cashEq

theorem decision : GovernProof.Success (CreateWire.entry p s) ↔ Request s p xs len e keys := by
  constructor
  · rintro ⟨post,ok⟩
    exact (commit h ok).1
  · rintro ⟨sh,_,enough,out,dispatch⟩
    obtain ⟨proto,mk,ready,valid,b,addr,_⟩ := (CreateGrant.host ..).mp dispatch
    obtain ⟨t,u,w,auth,op⟩ := (admitted h sh b).mpr ⟨proto,mk,ready,addr,enough⟩
    obtain ⟨post,step,_⟩ := (finished h sh auth op).2 valid
    exact ⟨post,(parsed h sh post).mpr ⟨t,u,b,w,auth,op,step⟩⟩

end Program.BankGrantDecision
