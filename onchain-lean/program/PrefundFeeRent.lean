import PrefundFeeSigned

namespace Program.PrefundFeeRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PrefundFeeRule (result commit proposed)
open BankWire (message)
open OwnerPair (program)
open PrefundFeeStored (Written)
open PrefundFeeBank (Bank prepared)
open CreateBank (funds)
variable {s t : SvmState} {x p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {rows : List Row}
    {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec} {out : List Row}

/-- The supported local bank checks rent on the actual remaining payer
balance. The no-transfer branch leaves a below-minimum payer
unchanged. A fresh debit must leave zero or at least the minimum. -/
def settle (s : SvmState) (x : Ptr) : SvmStep Unit → Option SvmState
  | .err _ _ => none
  | .ok _ t => if decide (funds t x = funds s x ∨ funds t x = 0 ∨ 128*s.rent.lamportsPerByteYear.toNat ≤ funds t x)
      then some t else none

variable (q : Bank s p len xs env rt rows)
include q

theorem settled (op : PrefundFee.entry p s = .ok () t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧ proposed rt (message s p xs len) a b d sys = some n ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) rt (message s p xs len) a b d n ∧
      commit rt (message s p xs len) rows =
        if decide (funds t (accPtr p xs 0) = funds s (accPtr p xs 0) ∨
            funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (result rt (message s p xs len) a b d sys n) else none := by
  obtain ⟨a,b,d,sys,n,rfl,req,ok,write⟩ := PrefundFeeSigned.applied q op
  obtain ⟨sel,diff,head,_⟩ := PrefundFeePlan.proposedIff.mp req
  have rate := (prepared q sel diff head).payment.rate
  have enough := ok.2.1
  have balance := (prepared q sel diff head).payment.balance
  refine ⟨a,b,d,sys,n,rfl,req,write,?_⟩
  rw [PrefundFeePlan.returned (PrefundFeePlan.requested.mpr ⟨n,req,ok,rfl⟩),write.debit,balance,← rate]
  simp only [decide_eq_true_eq]
  split <;> split <;> first | rfl | omega

theorem accepted :
    (∃ t, settle s (accPtr p xs 0) (PrefundFee.entry p s) = some t) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  cases op : PrefundFee.entry p s with
  | err c st =>
    have none := (PrefundFeeSigned.refused q).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨a,b,d,sys,n,_,_,_,eq⟩ := settled q op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) rows = none ↔
    settle s (accPtr p xs 0) (PrefundFee.entry p s) = none := by
  have h := not_congr (accepted q)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using h.symm

end Program.PrefundFeeRent
