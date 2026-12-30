import BankRiskLayoutDecision

namespace Program.BankRiskLayoutSigned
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
open BankRiskLayoutDecision BankCreationFailure

def Receipt (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Env) (keys : Nat → Key) : SvmStep Unit → Prop
  | .ok _ post => Request s p xs len e keys ∧ Output s post p xs len e
  | .err code post =>
    ¬ Request s p xs len e keys ∧ Failure s p xs len .layout code post ∧
    OwnerReceipt.visible s (.err code post) = s

theorem refused (h : Context s p xs len e keys) :
    (¬ Request s p xs len e keys) ↔
    ∃ code post, CreateWire.entry p s = .err code post ∧
      Failure s p xs len .layout code post ∧ OwnerReceipt.visible s (CreateWire.entry p s) = s :=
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

theorem settled (input : Engine.Inputs) (h : Context s p xs len input.env keys)
    (profile : Profile (CreateRent.schedule s.rent) input.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent 64)
    (ok : CreateWire.entry p s = .ok () t) :
    BankCreationRent.Projected s t p xs len input .layout 3 64 := by
  obtain ⟨⟨sh,_,paid,out,dispatch⟩,call,_,empty,key,prog,debit,credit,_⟩ := commit h ok
  have cnt : xs.length = 5 := sh.fits.1
  have ready := ((CreateLayout.host ..).mp dispatch).1
  have stable : BankSingleRent.Stable [row s p xs 1,row s p xs 2] [row s p xs 1,row s p xs 2] [cash xs 1,cash xs 2] :=
    .cons rfl rfl (.cons rfl rfl .nil)
  exact BankCreationRent.settled input h.bank.selector (table h sh) h.bank.canonical
    (by omega : 3 < xs.length) (by decide) (congrArg UInt64.toNat sh.fresh.2)
    rfl (by decide) (BankSignDecision.rows s p cnt) (by rw [cnt];rfl) rfl stable
    profile price ready paid debit credit empty key prog call

end Program.BankRiskLayoutSigned
