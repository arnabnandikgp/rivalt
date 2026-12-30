import FirmEntered

namespace Program.FirmFields
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {actor book out : Raw} {msg : Bytes} {move : Bool}
    {xs : List SerializedAccSpec} {keys : Nat → Key}
open FirmRule
variable {e : FirmRule.Env}

def Effect (e : Env) (book out : Raw) (msg : Bytes) (move : Bool) : Prop :=
  (word out 114).toNat = (word book 114).toNat + 1 ∧
  word out 122 = word book 122 ∧
  out.data.drop 187 = book.data.drop 187 ∧
  (∀ i n, i+n ≤ 106 → Wire.read out.data i n = Wire.read book.data i n) ∧
  if move then
    word out 106 = word book 106 ∧ byte out 186 = 1 ∧
    word out 130 = value msg 16 ∧ word out 154 = e.slot ∧ word out 162 = e.time ∧
    word out 138 ≤ word out 130 ∧ word out 130 ≤ word out 146 ∧
    (∀ i n, (138 ≤ i ∧ i+n ≤ 154) ∨ 170 ≤ i →
      Wire.read out.data i n = Wire.read book.data i n)
  else
    (word out 106).toNat = (word book 106).toNat + 1 ∧ byte out 186 = 0 ∧
    (∀ i n, 122 ≤ i → i+n ≤ 186 → Wire.read out.data i n = Wire.read book.data i n)

theorem tail {bs : Bytes} {i : Nat} {x : UInt64} (fit : i+8 ≤ bs.length) (n : Nat) (hi : i+8 ≤ n) :
    (write64 bs i x).drop n = bs.drop n := by
  have post := (overwrite bs (encode 8 x.toNat) i (by rw [Wire.width];exact fit)).2.2.2
  rw [Wire.width] at post
  have h := congrArg (List.drop (n-(i+8))) post
  rw [List.drop_drop,List.drop_drop,Nat.add_sub_of_le hi] at h
  exact h

theorem revoked (e : Env) (msg : Bytes) (size : book.data.length = 1750) (fit : room book false) :
    Effect e book (changed e book msg false) msg false := by
  simp only [room,Bool.and_eq_true,Bool.false_or,decide_eq_true_eq] at fit
  let g := word book 106+1
  let n := word book 114+1
  let xs := write64 book.data 106 g
  let ys := write64 xs 114 n
  have fg : 106+8 ≤ book.data.length := by omega
  have fn : 114+8 ≤ xs.length := by rw [show xs.length = book.data.length from length64 _ _ _ fg];omega
  have endAt : 186+[(0:UInt8)].length ≤ ys.length := by
    unfold ys xs
    rw [length64 _ _ _ fn,length64 _ _ _ fg,size];decide
  have flag := overwrite ys [0] 186 endAt
  have dis (i w : Nat) (hi : i+w ≤ 186) :
      Wire.read (put ys 186 [0]) i w = Wire.read ys i w := disjointPut _ _ _ i w endAt (.inl hi)
  have gen : Wire.read (put ys 186 [0]) 106 8 = g.toNat :=
    (dis _ _ (by decide)).trans ((disjoint64 xs 114 n fn 106 8 (.inl (by decide))).trans
      (read_write64 book.data 106 g fg))
  have seq : Wire.read (put ys 186 [0]) 114 8 = n.toNat :=
    (dis _ _ (by decide)).trans (read_write64 xs 114 n fn)
  have stable (i w : Nat) (lo : 122 ≤ i) (hi : i+w ≤ 186) :
      Wire.read (put ys 186 [0]) i w = Wire.read book.data i w :=
    (dis i w hi).trans ((disjoint64 xs 114 n fn i w (.inr lo)).trans
      (disjoint64 book.data 106 g fg i w (.inr (by omega))))
  let final := put ys 186 [0]
  change Effect e book {book with data := final} msg false
  simp only [Effect,Bool.false_eq_true,ite_false,word,byte,final,seq,gen,UInt64.ofNat_toNat]
  refine ⟨?_,congrArg UInt64.ofNat (stable 122 8 (by decide) (by decide)),?_,?_,?_,?_,stable⟩
  · exact u64_add_ofNat_toNat_noWrap (k := 1) fit.1
  · exact flag.2.2.2.trans ((tail (x := n) fn 187 (by decide)).trans (tail fg _ (by decide)))
  · intro i w hi
    exact (dis i w (by omega)).trans ((disjoint64 xs 114 n fn i w (.inl (by omega))).trans
      (disjoint64 book.data 106 g fg i w (.inl hi)))
  · exact u64_add_ofNat_toNat_noWrap (k := 1) fit.2
  · have v : Wire.read final 186 1 = 0 := congrArg Wire.decode flag.2.2.1
    exact congrArg UInt8.ofNat v

end Program.FirmFields
