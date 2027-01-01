import LaneEndTransition

namespace Program.LaneEndEventWord
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts Governance EventBuffer FundBuffer
variable {b r m p : Ptr} {xs ys : Bytes} {cap n : Nat}

theorem putWord (pre : Prefix cap s t b xs n) (a : Ptr) (space : 16+n+8 ≤ cap := by decide) :
    ∃ post, storeU64 (b+16) (UInt64.ofNat n) a t = .ok () post ∧
      Prefix cap s post b (xs ++ encode 8 a.toNat) (n+8) :=
  ⟨_,rfl,wide pre.frame _ _ pre.atEnd (by rw [pre.length];exact space),
    by rw [List.length_append,width,pre.length,Nat.add_assoc]⟩

theorem putByte (pre : Prefix cap s t b xs n) (a : UInt8) (space : 16+n+1 ≤ cap := by decide) :
    ∃ post, storeU8 (b+16) (UInt64.ofNat n) a t = .ok () post ∧
      Prefix cap s post b (xs ++ [a]) (n+1) :=
  ⟨_,rfl,single pre.frame _ _ pre.atEnd (by rw [pre.length];exact space),
    by rw [List.length_append,pre.length,Nat.add_assoc];rfl⟩

theorem split (k j v : Nat) : encode (k+j) v = encode k v ++ encode j (v / 256^k) := by
  induction k generalizing v with
  | zero => simp [encode]
  | succ k ih =>
    rw [Nat.succ_add,encode,encode,ih,Nat.div_div_eq_div_mul,Nat.pow_succ',List.cons_append]

theorem low (n : Nat) (small : n < 2^64) :
    encode 16 n = encode 8 n ++ encode 8 0 := by
  rw [show 16 = 8+8 by rfl,split 8 8, Nat.div_eq_of_lt (show n < 256^8 from small)]

theorem slice (xs : Bytes) (i j : Nat) (fit : i+j ≤ xs.length) :
    (xs.drop i).take j = encode j (Wire.read xs i j) := by
  have h := (Output.recover ((xs.drop i).take j)).2
  rw [show ((xs.drop i).take j).length = j by simp;omega] at h
  exact h.symm

end Program.LaneEndEventWord
