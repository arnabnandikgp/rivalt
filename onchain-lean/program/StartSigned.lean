import StartBank

namespace Program.StartSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open StartRule (attempt proposed permitted)
open CollectSequence (bind refused)
open GovernProof (Success)
open BankWire (message)
open StartInput (many)
open StartRoute (alloc headers call)
open StartStored (Written)
open StartBank (Bank prepared)
variable {s t u : SvmState} {p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {rows : List Row}
    {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec} {out : List Row}

variable (q : Bank s p len xs env rt rows)
include q

theorem applied (op : OrderStart.run p rt.env.height s = .ok () t) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧ proposed rt (message s p xs len) a b d sys = some n ∧
      permitted rt a b ∧ Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
        rt (message s p xs len) a b n := by
  have bank := q.input.bank
  have size : 4 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    rw [StartRoute.small bank.wire (Nat.lt_of_not_ge bad)] at op
    contradiction
  rw [StartRoute.dispatch bank.wire bank.low size] at op
  split at op
  · rename_i sel
    have sz := q.input.count
    match rows with
    | [] | [_] | [_,_] | [_,_,_] => simp at sz;omega
    | a::b::d::sys::tail =>
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,h,body⟩ := op
      obtain ⟨diff,head,rfl⟩ := (StartInput.check q.input).mp h
      obtain ⟨four,n,req,ok,effect⟩ := StartEffect.applied (prepared q sel diff head) body
      have num := congrArg UInt64.toNat four
      rw [MakerRoute.countEq bank.wire,show (4:Ptr).toNat = 4 by rfl] at num
      have empty : tail = [] := by
        apply List.eq_nil_of_length_eq_zero
        simp only [List.length_cons] at sz;omega
      exact ⟨a,b,d,sys,n,by rw [empty],req,ok,
        StartStored.written (StartSpace.layout q.input diff) bank.low
          (StartInput.slots q.input diff).margin.data ok.1 effect⟩
  · split at op <;> contradiction

theorem complete : Success (OrderStart.run p rt.env.height s) ↔
    ∃ out, attempt rt (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨a,b,d,sys,n,rfl,req,ok,_⟩ := applied q op
    exact ⟨_,StartPlan.requested.mpr ⟨n,req,ok,rfl⟩⟩
  · rintro ⟨out,step⟩
    obtain ⟨a,b,d,sys,n,rfl,req,ok,_⟩ := StartBank.shape step
    obtain ⟨sel,diff,head,_⟩ := StartPlan.proposedIff.mp req
    have bank := q.input.bank
    have sz : xs.length = 4 := q.input.count.symm
    rw [StartRoute.dispatch bank.wire bank.low (many q.input),ite_eq_left sel,call,
      bind (show headers p len xs s = .ok () s from (StartInput.check q.input).mpr ⟨diff,head,rfl⟩)]
    unfold alloc
    rw [sz]
    exact StartEffect.accepts (prepared q sel diff head) req ok

theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, OrderStart.run p rt.env.height s = .err code st ∧
      OwnerReceipt.visible s (OrderStart.run p rt.env.height s) = s := by
  constructor
  · intro no
    apply BankShape.rollback
    intro ok
    obtain ⟨_,hit⟩ := (complete q).mp ok
    rw [no] at hit;contradiction
  · rintro ⟨_,_,err,_⟩
    cases step : attempt rt (message s p xs len) rows with
    | none => rfl
    | some out =>
      obtain ⟨_,hit⟩ := (complete q).mpr ⟨out,step⟩
      rw [err] at hit;contradiction

end Program.StartSigned
