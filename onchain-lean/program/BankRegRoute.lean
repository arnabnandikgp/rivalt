import BankRegTerms

namespace Program.BankRegRoute
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankRegWire BankRegExtra BankWire
variable {xs : List SerializedAccSpec} {op : Op}

def body (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) : SolanaM Unit :=
  let x := RegisterTree.slots p xs len
  match op with
  | .root => RegisterTree.issue x (RegisterTree.root x)
  | .child => RegisterTree.issue x (RegisterChild.child x)
  | .page => RegisterPageRoute.issue x
  | .cross => Register.cross x.g x.src x.dst x.sys x.pid
  | .residual => Register.residual x.g x.src (accPtr p xs 2)
      (accPtr p xs 3) (accPtr p xs 4) x.pid
  | .position => Register.position x.g x.src (accPtr p xs 2)
      (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) x.pid

theorem route (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op)
    (fits : Fits xs len op) :
    RegisterWire.entry p s = body p xs len op s := by
  rw [BankRegWire.decode h tag,ite_eq_left (Nat.le_of_eq fits.1.symm),ite_eq_left fits.2]
  have many := Nat.le_of_eq fits.1.symm
  rw [fits.1]
  cases op
  · rw [step,RegisterWire.root,SetupDispatch.advance _ (h.wire.parse4_valid many)]
    simp only [body,← RegisterTree.parts]
    rfl
  · rw [step,RegisterWire.child,SetupDispatch.advance _ (h.wire.parse4_valid many)]
    simp only [body,← RegisterChild.parts]
    rfl
  · rw [step,RegisterWire.page,SetupDispatch.advance _ (h.wire.parse4_valid many)]
    rfl
  · rw [step,RegisterWire.cross,SetupDispatch.advance _ (h.wire.parse4_valid many)]
    rfl
  · rw [step,RegisterWire.residual,SetupDispatch.advance _ (h.wire.parse5_valid many)]
    rfl
  · rw [step,RegisterWire.position,SetupDispatch.advance _ (h.wire.parse6_valid many)]
    rfl

def Routed (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) (op : Op) :=
  Fits xs len op ∧ GovernProof.Success (body p xs len op s)

theorem iff_body (h : BankObserved.Input s p xs len) (tag : Selector s p xs len op) :
    GovernProof.Success (RegisterWire.entry p s) ↔ Routed s p xs len op := by
  constructor
  · rintro ⟨post,ok⟩
    have fits := required h tag ok
    rw [route h tag fits] at ok
    exact ⟨fits,post,ok⟩
  · rintro ⟨fits,ok⟩
    rw [route h tag fits]
    exact ok

end Program.BankRegRoute
