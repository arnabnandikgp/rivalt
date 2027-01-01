import BudgetChangeRule
import OwnerDelegate

namespace Program.BudgetChangeFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

/-- All five quantities are read back from the committed byte array. -/
structure Fields (data msg : Bytes) : Prop where
  size : (updated data msg).length = data.length
  maximum : Wire.read (updated data msg) 42 8 = limit msg
  stress : Wire.read (updated data msg) 50 2 = BudgetChangeRule.stress msg
  revision : BudgetChangeRule.revision (updated data msg) = BudgetChangeRule.revision data + 1
  assigned : BudgetChangeRule.assigned (updated data msg) = BudgetChangeRule.assigned data
  sequence : BudgetChangeRule.sequence (updated data msg) = BudgetChangeRule.sequence data + 1

private theorem apart {i j n k x : Nat} (ok : i + k ≤ data.length)
    (sep : j + n ≤ i ∨ i + k ≤ j) :
    Wire.read (Wire.put data i (encode k x)) j n = Wire.read data j n :=
  disjointPut _ _ _ _ _ (by rw [width];exact ok) (by rw [width];exact sep)

theorem fields (size : 76 ≤ data.length) (validity : valid data msg) :
    Fields data msg := by
  let a := Wire.put data 42 (encode 8 (limit msg))
  let b := Wire.put a 50 (encode 2 (stress msg))
  let c := Wire.put b 52 (encode 8 (revision data + 1))
  have one : a.length = data.length :=
    (overwrite data (encode 8 (limit msg)) 42 (by rw [width];omega)).1
  have two : b.length = a.length :=
    (overwrite a (encode 2 (stress msg)) 50 (by rw [width];omega)).1
  have three : c.length = b.length :=
    (overwrite b (encode 8 (revision data + 1)) 52 (by rw [width];omega)).1
  have four : (updated data msg).length = c.length :=
    (overwrite c (encode 8 (sequence data + 1)) 68 (by rw [width];omega)).1
  have tail : updated data msg = Wire.put c 68 (encode 8 (sequence data + 1)) := rfl
  have ba : 50+2 ≤ a.length := by omega
  have bb : 52+8 ≤ b.length := by omega
  have bc : 68+8 ≤ c.length := by omega
  have bd : 42+8 ≤ data.length := by omega
  refine ⟨four.trans (three.trans (two.trans one)),?_,?_,?_,?_,?_⟩
  · rw [tail,apart bc (by decide +revert)]
    unfold c
    rw [apart bb (by decide +revert)]
    unfold b
    rw [apart ba (by decide +revert)]
    exact read_put _ _ _ _ bd (OwnerDelegate.readBound msg 16 8)
  · rw [tail,apart bc (by decide +revert)]
    unfold c
    rw [apart bb (by decide +revert)]
    exact read_put _ _ _ _ ba (OwnerDelegate.readBound msg 24 2)
  · unfold revision
    rw [tail,apart bc (by decide +revert)]
    exact read_put _ _ _ _ bb validity.2.1
  · unfold assigned
    rw [tail,apart bc (by decide +revert)]
    unfold c
    rw [apart bb (by decide +revert)]
    unfold b
    rw [apart ba (by decide +revert)]
    exact apart (x:=limit msg) (j:=60) (n:=8) bd (by decide)
  · exact read_put _ _ _ _ bc validity.2.2

/-- Existing commitments remain covered, including when the requested
maximum equals the entirety of the outstanding assigned amount. This
does not assume the old maximum or require positive unused headroom. -/
theorem exclusive (size : 76 ≤ data.length) (validity : valid data msg)
    (commitments : List Nat) (reconciled : commitments.sum = assigned data) :
    commitments.sum = assigned (updated data msg) ∧
    commitments.sum ≤ Wire.read (updated data msg) 42 8 ∧
    Wire.read (updated data msg) 42 8 - commitments.sum = limit msg - assigned data := by
  have f := fields size validity
  rw [f.maximum,f.assigned,reconciled]
  exact ⟨rfl,validity.1.2.1,rfl⟩

end Program.BudgetChangeFields
