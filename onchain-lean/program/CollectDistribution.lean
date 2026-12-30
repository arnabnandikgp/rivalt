import CollectCredit

namespace Program.CollectDistribution
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit CollectCost CollectLedger CollectPost CollectFunding CollectQuote CollectPayment CollectEffect

/-! Locate a payment in the host list by its actual preceding
positions. Preserve their order, including zero-debt entries. -/
def paymentAt (total prior : Nat) (x : Row) : Collection :=
  ⟨x.market,settled x,delta prior (due x).toNat,due x,surplus total prior (due x).toNat⟩

theorem skip (total spent : Int) (xs ys : List Row) :
    (distribute total spent (xs ++ ys)).drop xs.length =
      distribute total (spent + debt xs) ys := by
  induction xs generalizing spent with
  | nil => simp [debt]
  | cons x xs ih =>
    rw [List.cons_append,distribute,List.length_cons,List.drop_succ_cons,ih]
    simp [debt,Int.add_assoc]

theorem item (xs : List Row) (x : Row) (ys : List Row) :
    (collections (xs ++ x :: ys))[xs.length]? =
      some (paymentAt (debt (xs ++ x :: ys)).toNat (debt xs).toNat x) := by
  let total := debt (xs ++ x :: ys)
  have p := CollectCharge.row total.toNat (debt xs).toNat x ys
  have pos : 0 ≤ total := nonnegative _
  rw [Int.toNat_of_nonneg pos,Int.toNat_of_nonneg (nonnegative xs)] at p
  have h := skip total 0 xs (x :: ys)
  rw [Int.zero_add,p] at h
  have head := congrArg (fun a : List Collection => a[0]?) h
  simpa only [List.getElem?_drop,Nat.add_zero,List.getElem?_cons_zero,collections,paymentAt,total]
    using head

theorem finish (xs : List Row) (x : Row) :
    (debt (xs ++ [x])).toNat = (debt xs).toNat + (due x).toNat := by
  have z : 0 ≤ due x := Int.le_max_left _ _
  have := nonnegative xs
  simp only [debt,List.map_append,List.sum_append,List.map_cons,List.map_nil,List.sum_cons,
    List.sum_nil] at *
  omega

theorem empty (total prior : Nat) (x : Row) (flat : due x = 0) :
    (paymentAt total prior x).pool = 0 ∧ (paymentAt total prior x).atoms = 0 ∧
    (paymentAt total prior x).dust = 0 := by
  simp [paymentAt,flat,delta,surplus]

theorem cost (x : Row) {total prior : Nat} (h : Budget total prior (due x).toNat) :
    (atoms prior (due x).toNat).toNat = (paymentAt total prior x).atoms.toNat := by
  rw [amount h]
  simp [paymentAt]

end Program.CollectDistribution
