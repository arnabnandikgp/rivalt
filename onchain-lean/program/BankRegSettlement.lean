import BankRegProduced

namespace Program.BankRegSettlement
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankSetupLedger BankSingleRent
open BankAuthority CreateBank
variable {xs : List SerializedAccSpec} {op : Op} {e : Env} {hash : Registry.Digest}
open BankRegAllocation BankWire BankTable

def remaining (t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (op : Op) :=
  funds t (accPtr p xs 0) :: (middle op (cash xs) ++
    [funds t (accPtr p xs (dest op)),cash xs (system op)])

def Projected (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (op : Op) (i : Engine.Inputs) :=
  let before := records s p xs
  let prior := initial op (cash xs)
  let r := CreateRent.schedule s.rent
  let bill := charge r i.env (row s p xs 0) (row s p xs (dest op)) (space op).toNat
  let done := Engine.dispatch i (message s p xs len) before
  done.accepted = true ∧
  Rent.steps r i.env.runtime (entry op) before prior = some [bill] ∧
  Rent.finalize r i.env.runtime before prior [bill] done =
    some (if Residual r (cash xs 0) bill.cost then
      ⟨done,remaining t p xs op,[bill.call],[bill.call]⟩
    else ⟨Engine.stop before,prior,[],[bill.call]⟩)

theorem zero (link : Linked s p xs len op e hash) :
    funds s (accPtr p xs (dest op)) = 0 := by
  cases op
  · exact congrArg UInt64.toNat link.view.fresh.funds
  · exact congrArg UInt64.toNat link.view.fresh.funds
  · exact congrArg UInt64.toNat link.fresh.funds
  · exact congrArg UInt64.toNat link.mapping.input.funds
  · exact congrArg UInt64.toNat link.fresh.funds
  · exact congrArg UInt64.toNat link.1.mapping.input.funds

theorem settled (i : Engine.Inputs)
    (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (link : Fits xs len op → Linked s p xs len op i.env i.digest)
    (table : Table s p xs len)
    (distinct : (row s p xs (dest op)).account.key ≠ (row s p xs 0).account.key)
    (profile : Profile (CreateRent.schedule s.rent) i.env (row s p xs 0) (cash xs 0))
    (price : CreateRent.Supported s.rent (space op)) (ok : RegisterWire.entry p s = .ok () t) :
    Projected s t p xs len op i := by
  have req := (BankRegReceipt.decision h tag link).mp ⟨t,ok⟩
  obtain ⟨fits,rule⟩ := req
  have l := link fits
  have result := BankRegReceipt.complete h tag link
  rw [ok] at result
  obtain ⟨paid,debit,credit,_⟩ := rentMoved result.2
  have small : (space op).toNat < 2^64 := (space op).toNat_lt
  have balance (j : Nat) (inside : j < count op) :
      funds s (accPtr p xs j) = cash xs j :=
    congrArg UInt64.toNat (slot table (i := j) (by rw [fits.1];exact inside)).balance
  have payer := balance 0 (by cases op <;> decide)
  have empty := (balance (dest op) (by cases op <;> decide)).symm.trans (zero l)
  rw [payer] at paid debit
  obtain ⟨ready,updated,out,events,call,stable,formed⟩ := BankRegProduced.created l rule
  have bounds := priced price
  have target : Target (CreateRent.schedule s.rent) (row s p xs 0) (row s p xs (dest op))
      (row s p xs (system op)) (space op).toNat :=
    ⟨ready,distinct,bounds.1,bounds.2⟩
  have sizes := planSize op (row s p xs)
  let z := (descriptor xs (system op)).lamports
  have plan := BankSingleRent.plan profile target z (entry op) stable sizes.1 sizes.2
  have done := BankSingleRent.final profile target z stable formed.2.2 formed.1 formed.2.1 paid small events
  have host : Engine.dispatch i (message s p xs len) (records s p xs) =
      Engine.Report.mk true (row s p xs 0 :: (updated ++ [out,row s p xs (system op)])) events none := by
    rw [Engine.exclusive _ _ _ (inventory op) tag.symm,allRows s p fits]
    change Engine.finish _ (Registry.dispatch i.env i.digest (args s p xs len) _) = _
    rw [canonical tag fits,call];rfl
  unfold Projected
  dsimp only
  rw [host,allRows s p fits,remaining,debit,credit]
  have prior : initial op (cash xs) = cash xs 0 :: (middle op (cash xs) ++ [0,z.toNat]) := by
    rw [initial,empty]
  rw [prior]
  exact ⟨rfl,plan,done⟩

end Program.BankRegSettlement
