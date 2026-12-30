import MakerQuoteLimits

namespace Program.MakerQuoteArea
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape (region start)
open MakerQuoteRule (offsets area)

theorem triangle (s n : Nat) :
    s*(n+1)*n/2 = s*n*(n-1)/2 + s*n := by
  have h : s*(n+1)*n = s*n*(n-1) + s*n*2 := by
    cases n with
    | zero => simp
    | succ k =>
      rw [Nat.succ_sub_one, Nat.mul_comm (s * (k.succ+1)),Nat.mul_left_comm,
          ← Nat.mul_add,← Nat.mul_assoc]
  omega

def rate (x : Bytes) (p i j : Nat) :=
  let r := region x p i
  r.offset + r.slope * (j-start x p i)

def point (x : Bytes) (p j i : Nat) :=
  if start x p i ≤ j ∧ j < (region x p i).stop then rate x p i j else 0

def spread (x : Bytes) (p j : Nat) :=
  ((List.range 8).map (point x p j)).sum

theorem next (x : Bytes) (p j i : Nat) :
    area x p (j+1) i = area x p j i + point x p j i := by
  unfold area point rate
  dsimp only
  split
  · rw [show min (j+1) (region x p i).stop - start x p i = j-start x p i+1 by omega,
        show min j (region x p i).stop = j by omega,Nat.add_sub_cancel,triangle]
    rw [Nat.add_mul,Nat.one_mul]
    omega
  · rw [show min (j+1) (region x p i).stop - start x p i =
          min j (region x p i).stop - start x p i by omega,Nat.add_zero]

theorem step (x : Bytes) (p j : Nat) :
    offsets x p (j+1) = offsets x p j + spread x p j := by
  unfold offsets spread
  induction List.range 8 with
  | nil => simp
  | cons a l ih =>
    simp only [List.map_cons,List.sum_cons,next,ih]
    omega

end Program.MakerQuoteArea
