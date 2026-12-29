import BankOwnerNames

namespace Program.BankRetireRequest
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)
open BankOwnerNames

/- The request refers to signed keys and the actual owner and margin
images. There are no successful steps or expected outputs in the rule. -/
def Request (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (r : Runtime) (keys : Nat → Key) :=
  8 ≤ len ∧ keys 0 ≠ keys 1 ∧ ∃ a d, xs = [a,d] ∧
    (message s p [a,d] len).take 8 = OwnerRetire.closeTag ∧
    (first s p a d).account.key = keys 0 ∧ (second s p a d).account.key = keys 1 ∧
    OwnerContract.Active r (first s p a d) (second s p a d) ∧
    BankPolicy.empty (second s p a d) ∧ BankPolicy.room (second s p a d)

end Program.BankRetireRequest
