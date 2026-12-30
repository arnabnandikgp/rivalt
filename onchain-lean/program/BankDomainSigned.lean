import BankDomainRent

namespace Program.BankDomainSigned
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

open BankDomainDecision BankCreationFailure

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Request s p xs len e keys ∧ Output s post p xs len e
  | .err code post =>
    ¬ Request s p xs len e keys ∧ Failure s p xs len .domain code post ∧
    OwnerReceipt.visible s (.err code post) = s

theorem refused (h : Context s p xs len e keys) :
    (¬ Request s p xs len e keys) ↔
    ∃ code post, CreateWire.entry p s = .err code post ∧
      Failure s p xs len .domain code post ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s :=
  BankCreationFailure.refused h.bank.wire h.bank.selector (decision h)

theorem complete (h : Context s p xs len e keys) :
    Receipt s p xs len e keys (CreateWire.entry p s) := by
  cases result : CreateWire.entry p s with
  | ok r post =>
    cases r
    exact commit h result
  | err code v =>
    have bad := failed h.bank.wire h.bank.selector result
    exact ⟨(refused h).mpr ⟨code,v,result,bad,by rw [result];rfl⟩,bad,rfl⟩

def Projected (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (input : Engine.Inputs) :=
  let x := layout p xs len
  let a := row s p xs
  let old := records s p xs
  let prior := (List.range xs.length).map (cash xs)
  let r := CreateRent.schedule s.rent
  let bills := BankDomainRent.bills r input.env (a 0) (a 2) (a 3) (a 4) (a 5) (a 6)
  let calls := bills.map Rent.Step.call
  let done := Engine.dispatch input (BankWire.message s p xs len) old
  let next := [funds post x.g,cash xs 1,cash xs 2,funds post x.d,cash xs 4,
    funds post x.v,funds post x.l,cash xs 7,cash xs 8]
  done.accepted = true ∧ Rent.steps r input.env.runtime BankDomainRent.op old prior = some bills ∧
  Rent.finalize r input.env.runtime old prior bills done =
    some (if Residual r (cash xs 0) (total s) then ⟨done,next,calls,calls⟩
    else ⟨Engine.stop old,prior,[],calls⟩)

theorem settled (input : Engine.Inputs) (h : Context s p xs len input.env keys)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (pd : CreateRent.Supported s.rent 82) (pv : CreateRent.Supported s.rent 165)
    (pl : CreateRent.Supported s.rent 76)
    (ok : CreateWire.entry p s = .ok () t) : Projected s t p xs len input := by
  obtain ⟨⟨sh,_,budget,d,v,l,dispatch⟩,call,_,dx,dk,dp,vx,vk,vp,lx,lk,lp,debit,cd,cv,cl,_,data,_⟩ :=
    commit h ok
  have cnt : xs.length = 9 := sh.fits.1
  have tab := table h sh
  let a := row s p xs
  have first : 0 < xs.length := by omega
  have distinct (i : Nat) (idx : i < xs.length) (nz : 0 < i) :
      (a i).account.key ≠ (a 0).account.key := by
    unfold a
    rw [BankAlias.named h.bank.canonical tab.original idx,
      BankAlias.named h.bank.canonical tab.original first]
    exact Ne.symm ((BankAlias.distinct h.bank.canonical).mp tab.original i idx 0 nz)
  obtain ⟨_,rd,rv,rl,_⟩ := (CreateDomainHost.host ..).mp dispatch
  let r := CreateRent.schedule s.rent
  have dom : Target r (a 0) (a 3) (a 8) 82 :=
    ⟨rd,distinct 3 (by omega) (by decide),(priced pd).1,(priced pd).2⟩
  have vault : Target r (a 0) (a 5) (a 8) 165 :=
    ⟨rv,distinct 5 (by omega) (by decide),(priced pv).1,(priced pv).2⟩
  have ledger : Target r (a 0) (a 6) (a 8) 76 :=
    ⟨rl,distinct 6 (by omega) (by decide),(priced pl).1,(priced pl).2⟩
  have bal : funds s (layout p xs len).g = cash xs 0 := congrArg UInt64.toNat (slot tab first).balance
  rw [bal] at budget
  let z := fun i => (descriptor xs i).lamports
  have plan := BankDomainRent.plan profile dom vault ledger (a 1) (a 2) (a 4) (a 7)
    (z 1) (z 2) (z 4) (z 7) (z 8)
  have done := BankDomainRent.final profile dom vault ledger (a 1) (a 7)
    (z 1) (z 2) (z 4) (z 7) (z 8) h.classic dx dk dp vx vk vp data lx lk lp budget
  have host : Engine.dispatch input (BankWire.message s p xs len) (records s p xs) =
      BankDomainRent.report (a 0) (a 1) (a 2) (BankRegWrite.image s t p xs 3 82)
        (a 4) (BankRegWrite.image s t p xs 5 165) (BankRegWrite.image s t p xs 6 76) (a 7) (a 8) := by
    rw [Engine.exclusive _ _ _ (BankCreationRent.inventory .domain) h.bank.selector.symm]
    change Engine.finish _ ((Creation.dispatch input.env (args s p xs len) _).map _) = _
    rw [call]
    rfl
  have prior : (List.range xs.length).map (cash xs) =
      [cash xs 0,cash xs 1,cash xs 2,0,cash xs 4,0,0,cash xs 7,cash xs 8] := by
    rw [cnt]
    change [cash xs 0,cash xs 1,cash xs 2,cash xs 3,cash xs 4,cash xs 5,cash xs 6,cash xs 7,cash xs 8] = _
    rw [show cash xs 3 = 0 from congrArg UInt64.toNat sh.domain.2,
      show cash xs 5 = 0 from congrArg UInt64.toNat sh.token.2,
      show cash xs 6 = 0 from congrArg UInt64.toNat sh.cash.2]
  unfold Projected
  dsimp only
  rw [host,rows s p cnt,prior,debit,cd,cv,cl]
  exact ⟨rfl,plan,done⟩

end Program.BankDomainSigned
