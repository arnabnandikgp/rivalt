import PackedSigned

namespace Program.PackedRent
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled)
open PackedPlan (number proposed permitted result commit)
open BankWire (message)
open PackedPayment (eligible)
open PackedStored (Written)
open PackedBank (Bank prepared)
open PackedRequest (requested)
open CreateBank (funds)
open StartRent (settle)
variable {s t : SvmState} {x p : Ptr} {a b c d sys : Row} {k : Key} {env : Governance.Env}
    {rt : StartRule.Runtime} {rows tail : List Row} {xs : List SerializedAccSpec} {len : Ptr}
    {n : UInt8} {out : List Row} {h : Ptr}

variable (q : Bank s p len xs env rt rows)
include q

theorem settled (op : PackedStart.run p rt.env.height s = .ok () t) :
    ∃ a b c d sys tail k, rows = a::b::c::d::sys::tail ∧
      proposed rt (message s p xs len) a b c d sys = some k ∧
      permitted rt (message s p xs len) a b c ∧
      reconciled rt b.raw c.raw (number (message s p xs len)) tail = true ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
        rt (message s p xs len) a b c k ∧
      commit rt (message s p xs len) rows =
        if decide (funds t (accPtr p xs 0) = 0 ∨
            128*s.rent.lamportsPerByteYear.toNat ≤ funds t (accPtr p xs 0)) then
          some (result rt (message s p xs len) a b c d sys tail k) else none := by
  obtain ⟨a,b,c,d,sys,tail,k,rfl,req,ok,book,write⟩ := PackedSigned.applied q op
  obtain ⟨sel,diff,head,_⟩ := eligible.mp req
  have rate := (prepared q sel diff head).payment.rate
  have enough := ok.1
  refine ⟨a,b,c,d,sys,tail,k,rfl,req,ok,book,write,?_⟩
  rw [PackedRequest.returned (requested.mpr ⟨k,req,ok,book,rfl⟩),write.debit,← rate]
  simp only [decide_eq_true_eq]
  split <;> split <;> first | rfl | omega

theorem accepted :
    (∃ t, settle s (accPtr p xs 0) (PackedStart.run p rt.env.height s) = some t) ↔
    ∃ out, commit rt (message s p xs len) rows = some out := by
  cases op : PackedStart.run p rt.env.height s with
  | err c st =>
    have none := (PackedSigned.refused q).mpr ⟨c,st,op,by rw [op];rfl⟩
    simp [commit,none,settle]
  | ok x t =>
    cases x
    obtain ⟨a,b,c,d,sys,tail,n,_,_,_,_,_,eq⟩ := settled q op
    rw [eq,settle]
    split <;> simp

theorem rollback : commit rt (message s p xs len) rows = none ↔
    settle s (accPtr p xs 0) (PackedStart.run p rt.env.height s) = none := by
  have h := not_congr (accepted q)
  simpa only [← Option.isSome_iff_exists,Option.not_isSome_iff_eq_none] using h.symm

end Program.PackedRent
