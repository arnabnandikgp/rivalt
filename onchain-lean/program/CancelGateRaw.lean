import CancelGateShape

namespace Program.CancelGateRaw
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open BankTable (descriptor member Data)
variable {s t u v : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {packed : Bool} {i n : Nat}

open BankObserved
open CancelGateInput (slots rows headers run)

open CancelGateShape (Shape)
/-- Only typed headers at original fixed slots use the passive premise.
No key uniqueness, size or executable restriction on the remaining
slots is needed. A service answer may fail. -/
structure Runtime (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) : Prop where
  bank : BankObserved.Input s p xs len
  space : 464 ≤ s.stackSp.toNat
  receiverId : BankWire.program s p xs len = e.runtime.clearing
  passive : Shape xs (receiver s p xs len) → ∀ i, 1 ≤ i → i ≤ 5 → (descriptor xs i).isExecutable = 0
  lookup : 7 ≤ xs.length → Shape xs (receiver s p xs len) →
    CancelGateBank.Responses s (slots p xs len) e (rows s p xs)

def Required (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  7 ≤ xs.length ∧ Shape xs (receiver s p xs len)

variable (h : Runtime s p xs len e)
include h

theorem input (yes : Required s p xs len) : CancelGateInput.Input s p xs len e := by
  obtain ⟨many,sh⟩ := yes
  exact ⟨h.bank.wire,h.bank.low,h.space,h.receiverId,many,CancelGateShape.original sh,
    ⟨by omega,sh.dom.width,h.passive sh 1 (by decide) (by decide)⟩,
    ⟨by omega,sh.market.width,h.passive sh 2 (by decide) (by decide)⟩,
    ⟨by omega,sh.layout.width,h.passive sh 3 (by decide) (by decide)⟩,
    ⟨by omega,sh.ma.width,h.passive sh 4 (by decide) (by decide)⟩,
    ⟨by omega,sh.exec.width,h.passive sh 5 (by decide) (by decide)⟩,
    h.lookup many sh⟩

theorem fixed (many : 7 ≤ xs.length) :
    Spec s (headers p len xs s) 464
      (Required s p xs len ∧ CancelGateCheck.Rule e (rows s p xs)) := by
  constructor
  · constructor
    · rintro ⟨t,op⟩
      have req : Required s p xs len :=
        ⟨many,(CancelGateShape.required h.bank h.space many op).1⟩
      exact ⟨req,(CancelGateInput.fixed (input h req)).iff.mp ⟨t,op⟩⟩
    · rintro ⟨req,rule⟩
      exact (CancelGateInput.fixed (input h req)).iff.mpr rule
  · exact fun _ op => (CancelGateShape.required h.bank h.space many op).2

end Program.CancelGateRaw
