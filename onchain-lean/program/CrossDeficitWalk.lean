import CrossDeficitAdmission
import CrossDeficitSnapshot

namespace Program.CrossDeficitWalk
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

abbrev Visit := Ptr → SolanaM Unit

def block (v : Visit) (count i : Ptr) : SolanaM Unit := do
  if count <= i then return ()
  v i
  if count <= i+1 then return ()
  v (i+1)
  if count <= i+2 then return ()
  v (i+2)
  if count <= i+3 then return ()
  v (i+3)

/-- The source has four groups of four. A refusal stops the walk at the first
failing row and preserves all earlier attempted writes and logs in that step. -/
def each (v : Visit) (i : Nat) : Nat → SolanaM Unit
  | 0 => pure ()
  | n+1 => do v (UInt64.ofNat i);each v (i+1) n

theorem unit (f : SolanaM Unit) : (f >>= fun _ => pure ()) = f := by
  funext s
  simp only [Bind.bind,SolanaM.bind]
  cases f s <;> rfl

theorem append (v : Visit) (i m n : Nat) :
    (each v i m >>= fun _ => each v (i+m) n) = each v i (m+n) := by
  induction m generalizing i with
  | zero => simp only [Nat.zero_add,Nat.add_zero,each,CreateInvoke.pureBind]
  | succ m ih =>
    rw [Nat.succ_add,each,each,GovernRole.assoc,show i+m.succ = i+1+m by omega,ih]

theorem segment (v : Visit) (n : Ptr) (i : Nat) (small : i ≤ 12) :
    block v n (UInt64.ofNat i) = each v i (min 4 (n.toNat-i)) := by
  have test (j : Nat) (sm : j ≤ 3) :
      (n ≤ UInt64.ofNat i+UInt64.ofNat j) ↔ n.toNat ≤ i+j := by
    rw [← UInt64.ofNat_add,UInt64.le_iff_toNat_le,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  have zero : (n ≤ UInt64.ofNat i) ↔ n.toNat ≤ i := by simpa using test 0 (by decide)
  have one : (n ≤ UInt64.ofNat i + 1) ↔ n.toNat ≤ i+1 := test 1 (by decide)
  have two : (n ≤ UInt64.ofNat i + 2) ↔ n.toNat ≤ i+2 := test 2 (by decide)
  have three : (n ≤ UInt64.ofNat i + 3) ↔ n.toNat ≤ i+3 := test 3 (by decide)
  have one' : UInt64.ofNat (i+1) = UInt64.ofNat i + 1 := UInt64.ofNat_add ..
  have two' : UInt64.ofNat (i+1+1) = UInt64.ofNat i + 2 := UInt64.ofNat_add i 2
  have three' : UInt64.ofNat (i+1+1+1) = UInt64.ofNat i + 3 := UInt64.ofNat_add i 3
  rw [block]
  simp only [zero,one,two,three]
  by_cases a : n.toNat ≤ i
  · rw [ite_eq_left a,show min 4 (n.toNat-i) = 0 by omega,each]
  rw [ite_eq_right a]
  by_cases b : n.toNat ≤ i+1
  · simp only [ite_eq_left b,show min 4 (n.toNat-i) = 1 by omega,each]
  by_cases c : n.toNat ≤ i+2
  · simp only [ite_eq_right b,ite_eq_left c,show min 4 (n.toNat-i) = 2 by omega,each,one']
  by_cases d : n.toNat ≤ i+3
  · simp only [ite_eq_right b,ite_eq_right c,ite_eq_left d,show min 4 (n.toNat-i) = 3 by omega,
      each,two',one']
  simp only [ite_eq_right b,ite_eq_right c,ite_eq_right d,show min 4 (n.toNat-i) = 4 by omega,
    each,three',two',one',unit]

def groups (v : Visit) (n : Ptr) : SolanaM Unit := do
  block v n 0
  block v n 4
  block v n 8
  block v n 12

theorem glue (v : Visit) (n : Ptr) (i : Nat) (hi : i ≤ 12) :
    (block v n (UInt64.ofNat i) >>= fun _ => each v (i+4) (n.toNat-(i+4))) =
      each v i (n.toNat-i) := by
  rw [segment v n i hi]
  by_cases small : n.toNat ≤ i+4
  · rw [Nat.min_eq_right (by omega : n.toNat-i ≤ 4),Nat.sub_eq_zero_of_le small,each,unit]
  · rw [Nat.min_eq_left (by omega : 4 ≤ n.toNat-i),append,show 4+(n.toNat-(i+4)) = n.toNat-i by omega]

theorem run (v : Visit) (n : Ptr) (h : n.toNat ≤ 16) : groups v n = each v 0 n.toNat := by
  have finish : block v n 12 = each v 12 (n.toNat-12) := by
    rw [← Nat.min_eq_right (by omega : n.toNat-12 ≤ 4)]
    exact segment v n 12 (by decide)
  have eight : (block v n 8 >>= fun _ => block v n 12) = each v 8 (n.toNat-8) := by
    rw [finish]
    exact glue v n 8 (by decide)
  have four : (block v n 4 >>= fun _ => do block v n 8;block v n 12) =
      each v 4 (n.toNat-4) := by
    rw [eight]
    exact glue v n 4 (by decide)
  rw [groups,four]
  exact glue v n 0 (by decide)

end Program.CrossDeficitWalk
