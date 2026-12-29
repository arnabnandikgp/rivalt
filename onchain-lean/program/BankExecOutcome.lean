import BankExecReport

namespace Program.BankExecOutcome
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow BankRegMiddle
variable {op : Op} {g d pid sys buf count space : Ptr} {o a y : Raw} {seeds : List Bytes}
open BankRegAllocation BankExecWindow RegisterLookup GovernCheck
open BankRegWrite BankSetupLedger BankExecStart
variable {events : List Bytes} {out : Raw}

/- A fixed shape predicate is checked independently for each selector.
The two entry implications require both a successful layout derivation
and a link for arbitrary well-shaped requests, including refusals. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (keys : Nat → Key) (hash : Registry.Digest) (form : Prop) :=
  form ∧ BankAlias.Distinct keys xs.length ∧ Rule s p xs len op e hash

structure Contract (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (keys : Nat → Key) (hash : Registry.Digest) (form : Prop) : Prop where
  bank : BankInput s p xs len e keys op
  required : ∀ t, RegisterWire.entry p s = .ok () t → form
  initial : form → Start xs len op
  unique : form → BankOriginal.Unique xs
  link : form → Linked s p xs len op e hash

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (e : Env) (keys : Nat → Key) (hash : Registry.Digest)
    (form : Prop) (failure : Ptr → SvmState → Prop) (step : SvmStep Unit) :=
  match step with
  | .ok () post => Request s p xs len op e keys hash form ∧
      Effects s post p xs len op e hash ∧ BankExecReport.Output s post p xs len op e hash
  | .err code scratch => ¬ Request s p xs len op e keys hash form ∧
      failure code scratch ∧ OwnerReceipt.visible s step = s

variable {form : Prop} (c : Contract s p xs len op e keys hash form)
include c

theorem decision :
    GovernProof.Success (RegisterWire.entry p s) ↔ Request s p xs len op e keys hash form := by
  have wire := c.bank.wire
  have tag := c.bank.selector
  constructor
  · rintro ⟨post,ok⟩
    have sh := c.required _ ok
    exact ⟨sh,(BankAlias.distinct c.bank.canonical).mp (c.unique sh),
      ((BankRegReceipt.decision wire tag (fun _ => c.link sh)).mp ⟨post,ok⟩).2⟩
  · rintro ⟨sh,_,yes⟩
    exact (BankRegReceipt.decision wire tag (fun _ => c.link sh)).mpr ⟨(c.initial sh).fits,yes⟩

theorem refused :
    (¬ Request s p xs len op e keys hash form) ↔
    ∃ code v, RegisterWire.entry p s = .err code v ∧
      OwnerReceipt.visible s (RegisterWire.entry p s) = s := by
  rw [← decision c]
  refine ⟨BankShape.rollback,?_⟩
  rintro ⟨_,_,bad,_⟩ ⟨_,ok⟩
  rw [bad] at ok
  contradiction

theorem complete {failure : Ptr → SvmState → Prop}
    (written : ∀ t, form → RegisterWire.entry p s = .ok () t →
      BankExecReport.Output s t p xs len op e hash)
    (failureProof : ∀ code v, RegisterWire.entry p s = .err code v → failure code v) :
    Receipt s p xs len op e keys hash form failure (RegisterWire.entry p s) := by
  cases result : RegisterWire.entry p s with
  | ok r post =>
    cases r
    have req := (decision c).mp ⟨post,result⟩
    refine ⟨req,?_,written _ req.1 result⟩
    rw [route c.bank.wire c.bank.selector (c.initial req.1).fits] at result
    exact BankRegRule.effects (c.link req.1) result
  | err code v =>
    exact ⟨(refused c).mpr ⟨code,v,result,by rw [result];rfl⟩,failureProof code v result,rfl⟩

omit c in
theorem settled (i : Engine.Inputs)
    (contract : Contract s p xs len op i.env keys i.digest form)
    (profile : Profile (CreateRent.schedule s.rent) i.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent (BankRegAllocation.space op))
    (ok : RegisterWire.entry p s = .ok () t) :
    BankRegSettlement.Projected s t p xs len op i := by
  have sh := contract.required _ ok
  exact BankExecReport.settled i contract.bank (contract.initial sh) (contract.unique sh)
    (contract.link sh) profile price ok

end Program.BankExecOutcome
