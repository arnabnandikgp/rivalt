import BankListingRent

namespace Program.BankListingSigned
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

open BankListingDecision BankCreationFailure

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Request s p xs len e keys ∧ Output s post p xs len e
  | .err code post =>
    ¬ Request s p xs len e keys ∧ Failure s p xs len .listing code post ∧
    OwnerReceipt.visible s (.err code post) = s

theorem refused (h : Context s p xs len e keys) :
    (¬ Request s p xs len e keys) ↔
    ∃ code post, CreateWire.entry p s = .err code post ∧
      Failure s p xs len .listing code post ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s :=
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
  let a := row s p xs
  let old := records s p xs
  let prior := (List.range xs.length).map (cash xs)
  let r := CreateRent.schedule s.rent
  let bills := [charge r input.env (a 0) (a 3) 83,charge r input.env (a 0) (a 4) 51]
  let calls := bills.map Rent.Step.call
  let done := Engine.dispatch input (BankWire.message s p xs len) old
  let next := [funds post (payer p xs),cash xs 1,cash xs 2,
    funds post (marketPtr p xs),funds post (statePtr p xs),cash xs 5]
  done.accepted = true ∧ Rent.steps r input.env.runtime BankListingRent.op old prior = some bills ∧
  Rent.finalize r input.env.runtime old prior bills done =
    some (if Residual r (cash xs 0) (CreateListBank.costBoth s) then ⟨done,next,calls,calls⟩
    else ⟨Engine.stop old,prior,[],calls⟩)

theorem settled (input : Engine.Inputs) (h : Context s p xs len input.env keys)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (pm : CreateRent.Supported s.rent 83) (ps : CreateRent.Supported s.rent 51)
    (ok : CreateWire.entry p s = .ok () t) : Projected s t p xs len input := by
  obtain ⟨⟨sh,_,paid,dom,out,state,dispatch⟩,call,_,ml,mk,mp,sl,sk,sp,debit,cm,cs,_⟩ := commit h ok
  have cnt : xs.length = 6 := sh.fits.1
  have tab := table h sh
  let a := row s p xs
  have first : 0 < xs.length := by omega
  have distinct (i : Nat) (idx : i < xs.length) (nz : 0 < i) :
      (a i).account.key ≠ (a 0).account.key := by
    unfold a
    rw [BankAlias.named h.bank.canonical tab.original idx,
      BankAlias.named h.bank.canonical tab.original first]
    exact Ne.symm ((BankAlias.distinct h.bank.canonical).mp tab.original i idx 0 nz)
  obtain ⟨_,_,market,st,_⟩ := (CreateListHost.host ..).mp dispatch
  let r := CreateRent.schedule s.rent
  have m : Target r (a 0) (a 3) (a 5) 83 :=
    ⟨market,distinct 3 (by omega) (by decide),(priced pm).1,(priced pm).2⟩
  have y : Target r (a 0) (a 4) (a 5) 51 :=
    ⟨st,distinct 4 (by omega) (by decide),(priced ps).1,(priced ps).2⟩
  have bal : funds s (payer p xs) = cash xs 0 := congrArg UInt64.toNat (slot tab first).balance
  rw [bal] at paid
  let z := fun i => (descriptor xs i).lamports
  have plan := BankListingRent.plan profile m y (a 1) (a 2) (z 1) (z 2) (z 5)
  have done := BankListingRent.final (domainOut := BankListingImage.changed s t p xs)
    (a := a 2) profile m y (a 1) (z 1) (z 2) (z 5) rfl ml mk mp sl sk sp paid
  have host : Engine.dispatch input (BankWire.message s p xs len) (records s p xs) =
      BankListingRent.report (a 0) (a 1) (BankListingImage.changed s t p xs)
        (BankRegWrite.image s t p xs 3 83) (BankRegWrite.image s t p xs 4 51) (a 5) := by
    rw [Engine.exclusive _ _ _ (BankCreationRent.inventory .listing) h.bank.selector.symm]
    change Engine.finish _ ((Creation.dispatch input.env (args s p xs len) _).map _) = _
    rw [call]
    rfl
  have prior : (List.range xs.length).map (cash xs) =
      [cash xs 0,cash xs 1,cash xs 2,0,0,cash xs 5] := by
    rw [cnt]
    change [cash xs 0,cash xs 1,cash xs 2,cash xs 3,cash xs 4,cash xs 5] = _
    rw [show cash xs 3 = 0 from congrArg UInt64.toNat sh.market.2,
      show cash xs 4 = 0 from congrArg UInt64.toNat sh.state.2]
  unfold Projected
  dsimp only
  rw [host,BankGrantDecision.rows s p cnt,prior,debit,cm,cs]
  exact ⟨rfl,plan,done⟩

end Program.BankListingSigned
