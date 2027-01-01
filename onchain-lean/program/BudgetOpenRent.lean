import BudgetOpenSigned

namespace Program.BudgetOpenRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open BudgetOpenRule (result commit proposed Fixed)
open BudgetOpenHeader (slots)
open BankWire (message)
open OwnerPair (program)
open BudgetOpenStored (Written)
open BudgetOpenBank (Bank prepared)
open CreateBank (funds)
variable {s t : SvmState} {x p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {rows : List Row}
    {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec} {out : List Row}

/-- The supported local bank checks rent on the actual remaining payer
balance. An unchanged payer may already be below exemption. -/
def settle (s : SvmState) (x : Ptr) : SvmStep Unit → Option SvmState
  | .err _ _ => none
  | .ok _ t => if decide (funds t x = funds s x ∨ funds t x = 0 ∨ 128*s.rent.lamportsPerByteYear.toNat ≤ funds t x)
      then some t else none

variable (q : Bank s p len xs env rt rows)
include q

theorem settled (op : BudgetOpen.entry p s = .ok () t) :
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt (message s p xs len) f = some n ∧
      Written s t (slots p len xs) rt (message s p xs len) f n ∧
      commit rt (message s p xs len) rows =
        if decide (funds t (accPtr p xs 0) = funds s (accPtr p xs 0) ∨
            funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (result rt (message s p xs len) f n) else none := by
  obtain ⟨f,n,rfl,req,ok,write⟩ := BudgetOpenSigned.applied q op
  obtain ⟨sel,diff,head,_⟩ := BudgetOpenPlan.proposedIff.mp req
  have rate := (prepared q sel diff head).payment.rate
  have enough := ok.1
  have prior : funds s (accPtr p xs 0) = f.gov.funds.toNat := (prepared q sel diff head).payment.balance
  refine ⟨f,n,rfl,req,write,?_⟩
  have debit : funds t (accPtr p xs 0) = f.gov.funds.toNat - BudgetOpenRule.charge rt f := write.debit
  rw [BudgetOpenPlan.returned (BudgetOpenPlan.requested.mpr ⟨n,req,ok,rfl⟩),debit,prior,← rate]
  simp only [decide_eq_true_eq]
  split <;> split <;> first | rfl | omega

theorem accepted :
    (∃ t, settle s (accPtr p xs 0) (BudgetOpen.entry p s) = some t) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  cases op : BudgetOpen.entry p s with
  | err c st =>
    have none := (BudgetOpenSigned.refused q).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨f,n,_,_,_,eq⟩ := settled q op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) rows = none ↔
    settle s (accPtr p xs 0) (BudgetOpen.entry p s) = none := by
  have h := not_congr (accepted q)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using h.symm

end Program.BudgetOpenRent
