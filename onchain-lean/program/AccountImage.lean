import Output

/-! Interpret the same serialized keys, flags and discriminators at both
sides of the program and host comparison. -/
namespace Program.AccountImage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Output

theorem unique {s : SvmState} {p : Ptr} {a b : Bytes}
    (len : a.length = b.length) (left : Span s p a) (right : Span s p b) :
    a = b := List.ext_getElem len (fun i hi hj => (left i hi).symm.trans (right i hj))

def pub (k : Pubkey) := encode 8 k.w0.toNat ++ (encode 8 k.w1.toNat ++
    (encode 8 k.w2.toNat ++ encode 8 k.w3.toNat))

theorem pubAt (s : SvmState) (p : Ptr) : Span s p (pub (readPubkey s p)) := by
  unfold pub readPubkey
  apply join (width ..) (word64 rfl)
  apply join (width ..) (word64 rfl)
  rw [UInt64.add_assoc,show UInt64.ofNat 8 + UInt64.ofNat 8 = 16 by rfl]
  apply join (width ..) (word64 rfl)
  rw [UInt64.add_assoc,show (16:UInt64) + UInt64.ofNat 8 = 24 by rfl]
  exact word64 rfl

theorem chop {x y : UInt64} {xs ys : Bytes}
    (same : encode 8 x.toNat ++ xs = encode 8 y.toNat ++ ys) : x = y ∧ xs = ys := by
  have head := congrArg (List.take 8) same
  have tail := congrArg (List.drop 8) same
  have first (a : UInt64) (as : Bytes) : (encode 8 a.toNat ++ as).take 8 = encode 8 a.toNat := by
    simpa only [width] using List.take_left (l₁ := encode 8 a.toNat) (l₂ := as)
  have rest (a : UInt64) (as : Bytes) : (encode 8 a.toNat ++ as).drop 8 = as := by
    simpa only [width] using List.drop_left (l₁ := encode 8 a.toNat) (l₂ := as)
  rw [first,first] at head
  rw [rest,rest] at tail
  have got := congrArg decode head
  rw [roundTrip _ _ x.toNat_lt,roundTrip _ _ y.toNat_lt] at got
  exact ⟨UInt64.toNat_inj.mp got,tail⟩

theorem samePub {x y : Pubkey} : pub x = pub y ↔ x = y := by
  refine ⟨fun h => ?_,congrArg pub⟩
  obtain ⟨a,rest⟩ := chop h
  obtain ⟨b,rest⟩ := chop rest
  obtain ⟨c,d⟩ := chop rest
  have z := congrArg decode d
  rw [roundTrip _ _ x.w3.toNat_lt,roundTrip _ _ y.w3.toNat_lt] at z
  have e := UInt64.toNat_inj.mp z
  cases x; cases y
  simp_all

def KeyAt (s : SvmState) (p : Ptr) (k : Key) := Span s p (encode 32 k.toNat)

theorem keyEq {s t : SvmState} {p q : Ptr} {x y : Key}
    (a : KeyAt s p x) (b : KeyAt t q y) :
    readPubkey s p = readPubkey t q ↔ x = y := by
  rw [← samePub,unique (by simp [pub,width]) (pubAt s p) a,
    unique (by simp [pub,width]) (pubAt t q) b]
  refine ⟨fun h => ?_,fun h => by rw [h]⟩
  have z := congrArg decode h
  rw [roundTrip _ _ x.isLt,roundTrip _ _ y.isLt] at z
  exact BitVec.eq_of_toNat_eq z

theorem asKey {s : SvmState} {p : Ptr} {m : Raw} (im : OwnerImage.BytesAt s p m.data)
    (i : Nat) (hi : i+32 ≤ m.data.length) : KeyAt s (p+UInt64.ofNat i) (key m i) := by
  have size : ((m.data.drop i).take 32).length = 32 := by
    simp only [List.length_take,List.length_drop]; omega
  obtain ⟨bound,eq⟩ := recover ((m.data.drop i).take 32)
  rw [size] at bound eq
  rw [KeyAt,key,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by exact bound),Wire.read,eq]
  apply slice im
  intro j _
  rw [UInt64.add_assoc,← UInt64.ofNat_add]

theorem asByte {s : SvmState} {p : Ptr} {m : Raw} (im : OwnerImage.BytesAt s p m.data)
    (i : Nat) (hi : i < m.data.length) :
    s.readU8 (p+UInt64.ofNat i) = byte m i := by
  have size : ((m.data.drop i).take 1).length = 1 := by
    simp only [List.length_take,List.length_drop]; omega
  obtain ⟨_,eq⟩ := recover ((m.data.drop i).take 1)
  rw [size] at eq
  have e := List.ext_getElem_iff.mp eq
  have first := e.2 0 (by simp [width]) (by omega)
  simp only [List.getElem_take,List.getElem_drop,Nat.add_zero] at first
  rw [SvmState.readU8,im.data _ hi,← first]
  rfl

theorem tagEq {s : SvmState} {p : Ptr} {data : Bytes} (im : OwnerImage.BytesAt s p data)
    (hi : 8 ≤ data.length) (x : UInt64) :
    s.readU64 p = x ↔ data.take 8 = encode 8 x.toNat := by
  have rd := OwnerImage.read64 im 0 hi
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero] at rd
  rw [← UInt64.toNat_inj,rd]
  constructor
  · intro same
    have back := (recover (data.take 8)).2
    rw [List.length_take,Nat.min_eq_left hi,same] at back
    exact back.symm
  · intro same
    rw [same,roundTrip _ _ x.toNat_lt]

theorem keyFrame {s t : SvmState} {p : Ptr} {k : Key} (h : KeyAt s p k)
    (keep : ∀ i, i < 32 → t.mem (p+UInt64.ofNat i) = s.mem (p+UInt64.ofNat i)) :
    KeyAt t p k := by
  intro i hi
  rw [keep _ (by simpa only [width] using hi),h _ hi]

end Program.AccountImage
