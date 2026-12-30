import MakerInitRule

namespace Program.MakerInitPlan
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

variable {system : Raw} {balance rest : Nat}

abbrev total (rt : MakerInitRule.Runtime) := rent rt 619 + rent rt 82

def remainderOK (rt : MakerInitRule.Runtime) (balance : Nat) :=
  balance == total rt || total rt + rent rt 0 ≤ balance

/-- A successful program return can still precede bank rollback. -/
def submitted (rt : MakerInitRule.Runtime) (msg : Bytes) (accounts : List Raw)
    (funds : List Nat) : Option (UInt8 × UInt8) := do
  let [who,b,a,system] := accounts | none
  let [balance,0,0,_] := funds | none
  guard (who.signer && who.account.writable && fresh b && fresh a &&
    system.account.key == 0 && system.executable)
  let (bk,bb) ← rt.find (MakerInitRule.bookSeeds who msg)
  let (pk,pb) ← rt.find (MakerInitRule.priceSeeds b)
  guard (bk == b.account.key && pk == a.account.key && bk != pk &&
    who.account.key != bk && who.account.key != pk)
  guard (decide (total rt ≤ balance))
  guard (MakerInitRule.terms rt msg)
  return (bb,pb)

def logs (rt : MakerInitRule.Runtime) (msg : Bytes) (accounts : List Raw) (funds : List Nat) :=
  match submitted rt msg accounts funds, accounts with
  | some _, who :: b :: _ => [configured who b msg]
  | _, _ => []

def receipt (rt : MakerInitRule.Runtime) (msg : Bytes) (who b system : Raw) (balance rest : Nat)
    (bb pb : UInt8) :=
  ([who.data,bookData who msg bb,priceData b pb,system.data],
    [balance-total rt,rent rt 619,rent rt 82,rest],[configured who b msg])

theorem finalization :
    MakerInitRule.create rt msg [who,b,a,system] [balance,0,0,rest] =
      if remainderOK rt balance then
        (submitted rt msg [who,b,a,system] [balance,0,0,rest]).map
          (fun bumps => receipt rt msg who b system balance rest bumps.1 bumps.2)
      else none := by
  apply Option.ext
  intro out
  cases remnant : remainderOK rt balance <;>
    unfold remainderOK total at remnant <;>
    simp only [MakerInitRule.create,submitted,total,receipt,remnant,Bool.and_false,Bool.and_true,
      Bool.false_eq_true,↓reduceIte] <;>
    simp [guard,Option.bind_eq_some_iff,and_assoc]

end Program.MakerInitPlan
