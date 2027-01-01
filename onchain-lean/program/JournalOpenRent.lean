import JournalOpenSigned

namespace Program.JournalOpenRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open JournalOpenStored (Written)
open JournalOpenBank (Bank prepared)
open CreateBank (funds)

/-- An unchanged low-balance System payer remains valid when no
transfer was needed. A debit must leave zero or at least exempt rent. -/
def settle (s : SvmState) (x : Ptr) : SvmStep Unit → Option SvmState
  | .err _ _ => none
  | .ok _ t => if decide (funds t x = funds s x ∨ funds t x = 0 ∨
      128*s.rent.lamportsPerByteYear.toNat ≤ funds t x) then some t else none

variable (b : Bank s p len xs env rt rows)
include b

theorem settled (op : JournalOpen.entry p s = .ok () t) :
    ∃ f n, rows = Fixed.list f [] ∧ proposed rt (message s p xs len) f = some n ∧
      permitted rt (message s p xs len) f ∧
      Written s t (slots p len xs) rt (message s p xs len) f n ∧
      commit rt (message s p xs len) rows =
        if decide (funds t (accPtr p xs 0) = funds s (accPtr p xs 0) ∨
            funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (result rt (message s p xs len) f n) else none := by
  obtain ⟨f,n,rfl,req,ok,write⟩ := JournalOpenSigned.applied b op
  obtain ⟨sel,diff,head,_⟩ := JournalOpenPlan.proposedIff.mp req
  have rate := (prepared b sel diff head).payment.rate
  have enough := ok.1
  have prior : funds s (accPtr p xs 0) = f.gov.funds.toNat :=
    (prepared b sel diff head).payment.balance
  refine ⟨f,n,rfl,req,ok,write,?_⟩
  have debit : funds t (accPtr p xs 0) = f.gov.funds.toNat - charge rt f := write.debit
  rw [JournalOpenPlan.returned (JournalOpenPlan.requested.mpr ⟨n,req,ok,rfl⟩),debit,prior,←rate]
  simp only [decide_eq_true_eq]
  split <;> split <;> first | rfl | omega

theorem accepted :
    (∃ t, settle s (accPtr p xs 0) (JournalOpen.entry p s) = some t) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  cases op : JournalOpen.entry p s with
  | err c st =>
    have none := (JournalOpenSigned.refused b).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨f,n,_,_,_,_,eq⟩ := settled b op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) rows = none ↔
    settle s (accPtr p xs 0) (JournalOpen.entry p s) = none := by
  have h := not_congr (accepted b)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using h.symm

end Program.JournalOpenRent
