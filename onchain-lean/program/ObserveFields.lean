import ObserveWrite
import GovernEmit

namespace Program.ObserveFields
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage ObserveProject

/-! Read the event payload back from the post-write snapshot. -/
structure Fields (r a m st f : Raw) (seq : UInt64) : Prop where
  domain : field r 11 32 = field a 11 32
  source : field r 75 60 = field m 42 4 ++ first f
  price : field r 135 32 = field f 54 32
  terms : field r 169 8 = field st 42 8
  number : field r 230 8 = encode 8 seq.toNat
  funding : field r 214 8 = field a 214 8

theorem parts (xs u v : Bytes) (i j n m : Nat) (pos : i+n = j)
    (lu : u.length = n) (lv : v.length = m) (room : i+(n+m) ≤ xs.length) :
    ((Wire.put xs i (u++v)).drop i).take n = u ∧
    ((Wire.put xs i (u++v)).drop j).take m = v := by
  have h := (overwrite xs (u++v) i (by simp only [List.length_append,lu,lv];exact room)).2.2.1
  rw [List.length_append,lu,lv] at h
  subst j
  rw [← List.drop_drop]
  constructor
  · have head := congrArg (List.take n) h
    rw [List.take_left' lu,List.take_take,Nat.min_eq_left (by omega : n ≤ n+m)] at head
    exact head
  · have tail := congrArg (List.drop n) h
    rw [List.drop_take,List.drop_left' lu,Nat.add_sub_cancel_left] at tail
    exact tail

theorem fields {a m st f : Raw} (ms : m.data.length = 83) (ss : st.data.length = 51)
    (fs : f.data.length = 102) (sz : a.data.length = 243) (seq : UInt64)
    (id : field a 75 4 = field m 42 4) : Fields (Observation.projected a m st f seq) a m st f seq := by
  obtain ⟨lf,lp,lt⟩ := lengths ms ss fs
  let x := Wire.put a.data 79 (publication f)
  let y := Wire.put x 169 (terms m st)
  have fx : 79+(publication f).length ≤ a.data.length := by omega
  have lx : x.length = 243 := (overwrite _ _ _ fx).1.trans sz
  have fy : 169+(terms m st).length ≤ x.length := by omega
  have ly : y.length = 243 := (overwrite _ _ _ fy).1.trans lx
  have lw : (encode 8 seq.toNat).length = 8 := width ..
  have fw : 230+(encode 8 seq.toNat).length ≤ y.length := by omega
  have old (i n : Nat) (h : i+n ≤ 230) :
      field (Observation.projected a m st f seq) i n = (y.drop i).take n :=
    outside _ _ _ _ fw (.inl h)
  have pub := parts a.data (first f) (field f 54 32) 79 135 56 32 rfl lf
    (by simp [field,fs]) (by omega)
  have rev := parts x (field st 42 8) (field m 79 4) 169 177 8 4 rfl
    (by simp [field,ss]) (by simp [field,ms]) (by omega)
  constructor
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inl (by decide)),
      outside _ _ _ _ fx (.inl (by decide))];rfl
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inl (by decide)),
      show 60 = 4+56 by rfl,List.take_add,List.drop_drop,outside _ _ _ _ fx (.inl (by decide)),← id]
    exact congrArg (field a 75 4 ++ ·) pub.1
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inl (by decide))]
    exact pub.2
  · rw [old _ _ (by decide)];exact rev.1
  · have h := (overwrite _ _ _ fw).2.2.1
    rw [lw] at h
    exact h
  · rw [old _ _ (by decide),outside _ _ _ _ fy (.inr (by omega)),
      outside _ _ _ _ fx (.inr (by omega))];rfl

end Program.ObserveFields
