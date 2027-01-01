import BudgetOpenStored

namespace Program.BudgetOpenRoute
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CollectSequence (bind)
open BankWire (message)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}

open BudgetOpenRule
variable {f : Fixed}

open BudgetOpenHeader (Slots slots)
open StartInput (Input)
variable {q : Slots}

variable {count : Ptr}

open BudgetOpenEffect (body)

def call (p len : Ptr) (xs : List SerializedAccSpec) : SolanaM Unit := do
  let q := slots p len xs
  BudgetOpenHeader.check q
  body q len (UInt64.ofNat xs.length)

variable (h : BankObserved.Input s p xs len)
include h

theorem small (few : xs.length < 5) (ok : BudgetOpen.entry p s = .ok () t) : False := by
  rw [BudgetOpenWire.decode h,ite_eq_right (Nat.not_le.mpr few)] at ok
  split at ok <;> contradiction

theorem dispatch (many : 5 ≤ xs.length) :
    BudgetOpen.entry p s = if selected (message s p xs len) then call p len xs s
      else .err Err.invalidInstructionData s := by
  rw [BudgetOpenWire.decode h,ite_eq_left many]
  split
  next sig =>
    have sz := congrArg List.length sig
    rw [List.length_take,show BudgetOpenWire.tag.length = 8 by rfl] at sz
    have sel : selected (message s p xs len) := ⟨by omega,sig⟩
    rw [ite_eq_left sel,BudgetOpen.parse,bind (h.wire.parse5_valid many)]
    rfl
  next bad =>
    exact (ite_eq_right (show ¬ selected (message s p xs len) from fun ok => bad ok.2)).symm

end Program.BudgetOpenRoute
