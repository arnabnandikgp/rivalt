import PrefundFeeRoute
import PrefundFeeStored

namespace Program.PrefundFeeBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open FeeOpenRule (selected header distinct)
open PrefundFeeRule (result attempt proposed permitted called)
open BankWire (message)
open OwnerPair (program)
open StartInput (Input many)
open PrefundFeeEffect (Ready)
open PrefundFeeRoute (headers)
variable {s : SvmState} {p n : Ptr} {a b d sys : Row} {rt : StartRule.Runtime} {msg : Bytes}
    {rows : List Row} {k : Key} {env : Governance.Env} {len h : Ptr} {xs : List SerializedAccSpec}
    {rest : List Row} {out : List Row}

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (env : Governance.Env)
    (rt : StartRule.Runtime) (rows : List Row) : Prop where
  input : Input s p len xs rt rows
  service : ∀ a b d sys rest, rows = a::b::d::sys::rest → selected (message s p xs len) →
    distinct a b d sys → header rt a b →
    PrefundFeeService.Runtime s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (program p xs len) (OwnerPair.message p xs) env rt (message s p xs len) a b d sys

/-- On the selected branch, System is reached only after parsing the
fixed slots, privilege checks and the proposed address match. -/
def Tried (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (rows : List Row) :=
  4 ≤ xs.length ∧ selected (message s p xs len) ∧ headers p len xs s = .ok () s ∧
    ∃ a b d sys tail, rows = a::b::d::sys::tail ∧
      PrefundFeePayment.Tried s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
        (accPtr p xs 3) (program p xs len) (OwnerPair.message p xs) d

theorem prepared (q : Bank s p len xs env rt (a::b::d::sys::rest))
    (sel : selected (message s p xs len)) (diff : distinct a b d sys) (head : header rt a b) :
    Ready s (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2) (accPtr p xs 3)
      (program p xs len) (OwnerPair.message p xs) env rt (message s p xs len) a b d sys :=
  PrefundFeeService.ready (q.service _ _ _ _ _ rfl sel diff head) (StartInput.slots q.input diff)
    head sel (Nat.le_trans (by decide) q.input.bank.room) diff (StartSpace.layout q.input diff)
    (BankLayout.instruction q.input.bank.wire q.input.bank.low).2.1

theorem shape (ok : attempt rt msg rows = some out) :
    ∃ a b d sys n, rows = [a,b,d,sys] ∧ proposed rt msg a b d sys = some n ∧
      permitted rt msg a b d ∧ result rt msg a b d sys n = out := by
  match rows with
  | [a,b,d,sys] =>
    obtain ⟨n,req,ok,eq⟩ := PrefundFeePlan.requested.mp ok
    exact ⟨a,b,d,sys,n,rfl,req,ok,eq⟩
  | [] | [_] | [_,_] | [_,_,_] | _::_::_::_::_::_ => simp [attempt] at ok

variable (q : Bank s p len xs env rt rows)
include q

theorem reached : Tried s p len xs rows ↔ called rt (message s p xs len) rows = true := by
  constructor
  · rintro ⟨_,sel,h,a,b,d,sys,tail,rfl,tried⟩
    obtain ⟨diff,head,_⟩ := (FeeOpenHeader.check q.input).mp h
    exact (PrefundFeePayment.reached (prepared q sel diff head).payment tail).mp tried
  · intro ok
    match rows with
    | [] | [_] | [_,_] | [_,_,_] => simp [called] at ok
    | a::b::d::sys::tail =>
      obtain ⟨k,req⟩ := Option.isSome_iff_exists.mp ok
      obtain ⟨sel,diff,head,_⟩ := PrefundFeePlan.proposedIff.mp req
      exact ⟨many q.input,sel,(FeeOpenHeader.check q.input).mpr ⟨diff,head,rfl⟩,
        a,b,d,sys,tail,rfl,(PrefundFeePayment.reached (prepared q sel diff head).payment tail).mpr ok⟩

end Program.PrefundFeeBank
