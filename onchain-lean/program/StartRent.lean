import StartSigned

namespace Program.StartRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (result commit proposed)
open BankWire (message)
open OwnerPair (program)
open StartStored (Written)
open StartBank (Bank prepared)
open CreateBank (funds)
variable {s t : SvmState} {x p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {rows : List Row}
    {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec} {out : List Row}

/-- The supported local bank checks rent on the actual remaining payer
balance. It may discard successful program writes. -/
def settle (s : SvmState) (x : Ptr) : SvmStep Unit → Option SvmState
  | .err _ _ => none
  | .ok _ t => if decide (funds t x = 0 ∨ 128*s.rent.lamportsPerByteYear.toNat ≤ funds t x)
      then some t else none

variable (q : Bank s p len xs env rt rows)
include q

theorem settled (op : OrderStart.run p rt.env.height s = .ok () t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧ proposed rt (message s p xs len) a b d sys = some n ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) rt (message s p xs len) a b n ∧
      commit rt (message s p xs len) rows =
        if decide (funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (result rt (message s p xs len) a b d sys n) else none := by
  obtain ⟨a,b,d,sys,n,rfl,req,ok,write⟩ := StartSigned.applied q op
  obtain ⟨sel,diff,head,_⟩ := StartPlan.proposedIff.mp req
  have rate := (prepared q sel diff head).payment.rate
  have enough := ok.1
  refine ⟨a,b,d,sys,n,rfl,req,write,?_⟩
  rw [StartPlan.returned (StartPlan.requested.mpr ⟨n,req,ok,rfl⟩),write.debit,← rate]
  simp only [decide_eq_true_eq]
  split <;> split <;> first | rfl | omega

theorem accepted :
    (∃ t, settle s (accPtr p xs 0) (OrderStart.run p rt.env.height s) = some t) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  cases op : OrderStart.run p rt.env.height s with
  | err c st =>
    have none := (StartSigned.refused q).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨a,b,d,sys,n,_,_,_,eq⟩ := settled q op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) rows = none ↔
    settle s (accPtr p xs 0) (OrderStart.run p rt.env.height s) = none := by
  have h := not_congr (accepted q)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using h.symm

end Program.StartRent
