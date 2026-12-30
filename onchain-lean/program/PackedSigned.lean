import PackedRequest

namespace Program.PackedSigned
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedRule (reconciled)
open PackedPlan (number proposed permitted attempt)
open CollectSequence (bind refused)
open GovernProof (Success)
open BankWire (message)
open PackedSpace (layout)
open PackedInput (many slots)
open PackedPayment (eligible)
open PackedRoute (headers call)
open PackedStored (Written)
open PackedBank (Bank prepared)
open PackedRequest (requested shape)
variable {s t u : SvmState} {p : Ptr} {a b c d sys : Row} {k : Key} {env : Governance.Env}
    {rt : StartRule.Runtime} {rows tail : List Row} {xs : List SerializedAccSpec} {len : Ptr}
    {out : List Row} {h : Ptr}

variable (q : Bank s p len xs env rt rows)
include q

theorem applied (op : PackedStart.run p rt.env.height s = .ok () t) :
    ∃ a b c d sys tail k, rows = a::b::c::d::sys::tail ∧
      proposed rt (message s p xs len) a b c d sys = some k ∧
      permitted rt (message s p xs len) a b c ∧
      reconciled rt b.raw c.raw (number (message s p xs len)) tail = true ∧
      Written s t (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
        rt (message s p xs len) a b c k := by
  have bank := q.input.bank
  have size : 5 ≤ xs.length := by
    apply Classical.byContradiction
    intro bad
    rw [PackedRoute.small bank.wire (Nat.lt_of_not_ge bad)] at op
    contradiction
  rw [PackedRoute.dispatch bank.wire bank.low size] at op
  split at op
  · rename_i sel
    have sz := q.input.count
    match rows with
    | [] | [_] | [_,_] | [_,_,_] | [_,_,_,_] => simp at sz;omega
    | a::b::c::d::sys::tail =>
      rw [call,bind_ok_iff,OwnerContext.one] at op
      obtain ⟨u,h,body⟩ := op
      obtain ⟨diff,head,rfl⟩ := (PackedInput.check q.input).mp h
      obtain ⟨k,req,ok,book,effect⟩ := PackedEffect.applied (prepared q sel diff head) body
      have im := slots q.input diff
      exact ⟨a,b,c,d,sys,tail,k,rfl,req,ok,book,PackedStored.written (layout q.input diff)
        bank.low im.base.margin.data ok.1 im.position.data effect⟩
  · split at op <;> contradiction

theorem complete : Success (PackedStart.run p rt.env.height s) ↔
    ∃ out, attempt rt (message s p xs len) rows = some out := by
  constructor
  · rintro ⟨t,op⟩
    obtain ⟨a,b,c,d,sys,tail,k,rfl,req,ok,book,_⟩ := applied q op
    exact ⟨_,requested.mpr ⟨k,req,ok,book,rfl⟩⟩
  · rintro ⟨out,step⟩
    obtain ⟨a,b,c,d,sys,tail,k,rfl,req,ok,book,_⟩ := shape step
    obtain ⟨sel,diff,head,_⟩ := eligible.mp req
    have bank := q.input.bank
    rw [PackedRoute.dispatch bank.wire bank.low (many q.input),ite_eq_left sel,call,
      bind (show headers p len xs s = .ok () s from (PackedInput.check q.input).mpr ⟨diff,head,rfl⟩)]
    exact PackedEffect.accepts (prepared q sel diff head) req ok book

theorem refused : attempt rt (message s p xs len) rows = none ↔
    ∃ code st, PackedStart.run p rt.env.height s = .err code st ∧
      OwnerReceipt.visible s (PackedStart.run p rt.env.height s) = s := by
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

end Program.PackedSigned
