import LaneEndFrame

namespace Program.LaneEndCounter
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open LaneEndFrame
variable {d : Loc} {x : Raw}

open LaneEndSigns

def next (a : Raw) (i : Nat) := set a i 8 (read a.data i 8+1)

def fits (a : Raw) (i : Nat) := read a.data i 8+1 < 2^64

variable {a : Ptr} {n i : Nat}

theorem size (im : At s a n x) (h : i+8 ≤ n) : (next x i).data.length = n :=
  (LaneEndField.len (by rw [im.size];exact h)).trans im.size

theorem bump (im : At s a n x) (h : i+8 ≤ n) :
    (fits x i ∧ ∃ post, Owner.bump a (UInt64.ofNat i) s = .ok () post ∧
      StoreImage.Updated s post a (next x i).data) ∨
    (¬fits x i ∧ Owner.bump a (UInt64.ofNat i) s = .err 6010 s) := by
  have bound : i+8 ≤ x.data.length := by rw [im.size];exact h
  rw [OwnerProof.bumpStep,OwnerRead.wordAt im.image i bound,Transfer.next]
  have lim : word x i < Custody.largest ↔ fits x i := by
    rw [UInt64.lt_iff_toNat_lt,wordNat,
      show Custody.largest.toNat = 18446744073709551615 by rfl,fits]
    omega
  by_cases ok : fits x i
  · rw [ite_eq_left (lim.mpr ok)]
    left
    refine ⟨ok,_,rfl,?_⟩
    have out := StoreImage.word im.image i (word x i+1) bound
    rw [write64,UInt64.toNat_add,wordNat,show (1:UInt64).toNat = 1 by rfl,
      Nat.mod_eq_of_lt (show read x.data i 8+1 < 2^64 from ok)] at out
    exact out
  · rw [ite_eq_right (mt lim.mp ok)]
    exact .inr ⟨ok,rfl⟩

theorem fail {α β : Type} {op : SolanaM α} {e : Ptr} (err : op s = .err e t)
    (k : α → SolanaM β) : (op >>= k) s = .err e t := by
  simp only [Bind.bind,SolanaM.bind,err]

end Program.LaneEndCounter
