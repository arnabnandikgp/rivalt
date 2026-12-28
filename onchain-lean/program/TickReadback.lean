import TickRevisit

namespace Program.TickReadback
open LeanSVM Venue Wire CashWire TickCell TickPatch TickRevisit

/-! Read the encoded cell back from the intermediate page. In particular
a negative quantity or weight must retain its sign. -/
structure Fits (c : Venue.Tick.Cell) : Prop where
  count : c.count < 2^32
  generation : c.generation < 2^64
  qty : c.q.natAbs < 2^127
  weight : c.weight.natAbs < 2^127
  cash : 0 ≤ c.cash ∧ c.cash < 2^128
  whole : 0 ≤ c.whole ∧ c.whole < 2^64

variable {r : Raw} {loc : Venue.Tick.Location} {i : Nat} {c : Venue.Tick.Cell}

theorem fits {x : Venue.Tick.Member} {g : Nat} (accepted : TickDeparture.accepts r i x g c) :
    Fits c ∧ 0 < c.generation := by
  obtain ⟨_,_,rem,b⟩ := accepted
  obtain ⟨gen,copy,num,_⟩ := Venue.Tick.removal rem
  have count : (entry r i).count < 2^32 := bound _ _ 4
  have generation : (entry r i).generation < 2^64 := bound _ _ 8
  simp [Venue.Tick.remove,guard,Option.bind_eq_some_iff] at rem
  obtain ⟨⟨ok,_,pos,_⟩,⟨_,_,lim⟩,eq⟩ := rem
  rw [eq] at lim
  have env := (TickProof.envelope c).mp lim
  simp [Venue.Tick.consistent,Nat.ne_of_gt pos] at ok
  simp only [Venue.Tick.backed,Bool.and_eq_true,decide_eq_true_eq,Portfolio.unit] at b
  refine ⟨⟨?_,?_,?_,?_,?_,?_⟩,?_⟩ <;> omega

theorem field (xs pre post : Bytes) (i k n x : Nat) (h : pre.length = k)
    (room : i ≤ xs.length) (limit : x < 256^n) :
    read (put xs i (pre ++ encode n x ++ post)) (i+k) n = x := by
  rw [Wire.put,Wire.read,List.append_assoc,List.append_assoc,List.append_assoc,← List.drop_drop,
    List.drop_left' (by rw [List.length_take];omega),List.drop_left' h,
    List.take_left' (width ..),roundTrip _ _ limit]

theorem signed (bytes : Bytes) (k : Nat) (x : Int) (size : x.natAbs < 2^127)
    (val : read bytes k 16 = (x % (256^16)).toNat) :
    RiskWire.signed bytes k 16 = x := by
  rw [RiskWire.signed,val]
  split <;> omega

theorem cell (size : r.data.length = 4393) (off : loc.offset < 64) (f : Fits c) :
    entry (Venue.Tick.writeCell r loc c) loc.offset = c ∧
    occupied (Venue.Tick.writeCell r loc c) loc.offset := by
  obtain ⟨one,two,_⟩ := sizes size off c
  let i := 41+60*loc.offset
  let j := 3881+8*loc.offset
  let xs := (Venue.Tick.writeCell r loc c).data
  have room : i ≤ (first r loc c).length := by unfold i;omega
  have part (pre post : Bytes) (k n x : Nat) (h : pre.length = k)
      (limit : x < 256^n) (endAt : k+n ≤ 60) (eq : data c = pre ++ encode n x ++ post) :
      read xs (i+k) n = x := by
    change read (put (second r loc c) j (Cross.enc 8 c.whole)) (i+k) n = x
    rw [disjointPut _ _ _ _ _ (by rw [Cross.enc,width,two];unfold j;omega)
      (.inl (by unfold i j;omega)),second,eq]
    exact field _ _ _ _ _ _ _ h room limit
  have count : read xs i 4 = c.count := by
    exact part [] (encode 8 c.generation ++ Cross.enc 16 c.q ++ Cross.enc 16 c.weight ++
      Cross.enc 16 c.cash) 0 4 _ rfl f.count (by decide) (by simp [data])
  have gen : read xs (i+4) 8 = c.generation :=
    part (encode 4 c.count) (Cross.enc 16 c.q ++ Cross.enc 16 c.weight ++ Cross.enc 16 c.cash)
      4 8 _ (width ..) f.generation (by decide) (by simp [data])
  have small (z : Int) : (z % (256^16)).toNat < 256^16 := by omega
  have q := signed xs (i+12) c.q f.qty (part (encode 4 c.count ++ encode 8 c.generation)
    (Cross.enc 16 c.weight ++ Cross.enc 16 c.cash) 12 16 _ (by simp [width]) (small _)
    (by decide) (by simp [data,Cross.enc]))
  have w := signed xs (i+28) c.weight f.weight
    (part (encode 4 c.count ++ encode 8 c.generation ++ Cross.enc 16 c.q)
    (Cross.enc 16 c.cash) 28 16 _ (by simp [width,Cross.enc]) (small _)
    (by decide) (by simp [data,Cross.enc]))
  have cash : (read xs (i+44) 16 : Int) = c.cash := by
    rw [part (encode 4 c.count ++ encode 8 c.generation ++ Cross.enc 16 c.q ++
      Cross.enc 16 c.weight) [] 44 16 _ (by simp [width,Cross.enc]) (small c.cash)
      (by decide) (by simp [data,Cross.enc])]
    have := f.cash
    omega
  have whole : (read xs j 8 : Int) = c.whole := by
    change (read (put (second r loc c) j (Cross.enc 8 c.whole)) j 8 : Int) = _
    rw [Cross.enc,read_put _ _ _ _ (by unfold j;omega) (by omega)]
    have := f.whole
    omega
  have eq : entry (Venue.Tick.writeCell r loc c) loc.offset = c := by
    change Venue.Tick.Cell.mk ⟨RiskWire.signed xs (i+12) 16,RiskWire.signed xs (i+28) 16,
      read xs (i+44) 16⟩ (read xs i 4) (read xs (i+4) 8) (read xs j 8) = _
    rw [q,w,cash,count,gen,whole]
  exact ⟨eq,by rw [occupied,eq,mask size off,(bits r c off).2 _ off,ite_eq_left rfl]⟩

end Program.TickReadback
