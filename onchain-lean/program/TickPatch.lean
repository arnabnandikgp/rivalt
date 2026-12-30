import TickRemainder

namespace Program.TickPatch
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage TickCell WideMemory
open WideDivide (pack)

/-! Build the exact page image from the final bitmap, selected cell and
whole-atom word. Relative order of the three disjoint writes is immaterial. -/
def data (c : Venue.Tick.Cell) :=
  encode 4 c.count ++ encode 8 c.generation ++ Cross.enc 16 c.q ++
    Cross.enc 16 c.weight ++ Cross.enc 16 c.cash

def bitmap (a : Raw) (i : Nat) (c : Venue.Tick.Cell) :=
  let old := Wire.read a.data 33 8
  if c.count == 0 then old &&& (2^64-1-2^i) else old ||| 2^i

def outside (a : Ptr) (i : Nat) (j : Ptr) :=
  ¬ inSpanNat (a+33) 8 j ∧ ¬ inSpanNat (ptr a i) 60 j ∧ ¬ inSpanNat (wholeAt a i) 8 j

structure Writes (s t : SvmState) (a : Ptr) (i : Nat) (raw : Raw) (c : Venue.Tick.Cell) : Prop where
  mask : (t.readU64 (a+33)).toNat = bitmap raw i c
  count : (t.readU32 (ptr a i)).toNat = c.count
  generation : (t.readU64 (ptr a i+4)).toNat = c.generation
  qty : value t (ptr a i+12) = pack c.q
  weight : value t (ptr a i+28) = pack c.weight
  funds : value t (ptr a i+44) = pack c.cash
  whole : (t.readU64 (wholeAt a i)).toNat = (c.whole%2^64).toNat
  keep : ∀ j, outside a i j → t.mem j = s.mem j
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s

variable {s t : SvmState} {a : Ptr} {i : Nat} {raw : Raw} {c : Venue.Tick.Cell}

theorem length (c : Venue.Tick.Cell) : (data c).length = 60 := by
  simp [data,Cross.enc,width]

theorem payload (h : Writes s t a i raw c) (endAt : (ptr a i).toNat+60 ≤ 2^64) :
    Output.Span t (ptr a i) (data c) := by
  let p := ptr a i
  have wide (j : Nat) (small : j ≤ 44) (x : Int) (v : value t (p+UInt64.ofNat j) = pack x) :
      Output.Span t (p+UInt64.ofNat j) (Cross.enc 16 x) := by
    have hi : p.toNat+60 ≤ 2^64 := endAt
    have pos : (p+UInt64.ofNat j).toNat = p.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    have b := WideMemory.bytes t (p+UInt64.ofNat j) (by unfold Fits;omega)
    rw [v] at b
    exact b.data
  have one := Output.join (n := 4) (width ..) (Output.word32 h.count) (Output.word64 h.generation)
  have two := Output.join (n := 12) (by simp [width]) one (wide 12 (by decide) c.q h.qty)
  have three := Output.join (n := 28) (by simp [width,Cross.enc]) two (wide 28 (by decide) c.weight h.weight)
  exact Output.join (n := 44) (by simp [width,Cross.enc]) three (wide 44 (by decide) c.cash h.funds)

theorem slice {xs ys : Bytes} {j : Nat} (room : i+ys.length ≤ xs.length)
    (old : ∀ h : j < xs.length, (j < i ∨ i+ys.length ≤ j) →
      t.mem (a+UInt64.ofNat j) = xs[j]) (h : Output.Span t (a+UInt64.ofNat i) ys)
    (fit : j < (Wire.put xs i ys).length) :
    t.mem (a+UInt64.ofNat j) = (Wire.put xs i ys)[j] := by
  have len : (xs.take i).length = i := by rw [List.length_take];omega
  have lim : j < xs.length := by rw [← (overwrite xs ys i room).1];exact fit
  unfold Wire.put at fit ⊢
  by_cases early : j < i
  · rw [List.getElem_append_left (by rw [List.length_append];omega),List.getElem_append_left
      (by omega),List.getElem_take]
    exact old lim (.inl early)
  by_cases mid : j < i+ys.length
  · rw [List.getElem_append_left (by rw [List.length_append];omega),
      List.getElem_append_right (by omega),← h (j-(xs.take i).length) (by omega),
      UInt64.add_assoc,← UInt64.ofNat_add,show i+(j-(xs.take i).length) = j by omega]
  · rw [List.getElem_append_right (by rw [List.length_append];omega),
      List.getElem_drop]
    simp only [List.length_append,len,show i+ys.length+(j-(i+ys.length)) = j by omega]
    exact old lim (.inr (by omega))

theorem updated {v : SvmState} (im : BytesAt s a raw.data) (sz : raw.data.length = 4393)
    (loc : Venue.Tick.Location) (off : loc.offset < 64) (h : Writes v t a loc.offset raw c)
    (before : ∀ j : Ptr, a.toNat ≤ j.toNat → outside a loc.offset j → v.mem j = s.mem j) :
    BytesAt t a (Venue.Tick.writeCell raw loc c).data := by
  let i := loc.offset
  let mask := encode 8 (bitmap raw i c)
  let one := Wire.put raw.data 33 mask
  let two := Wire.put one (41+60*i) (data c)
  let whole := Cross.enc 8 c.whole
  have fin : (Venue.Tick.writeCell raw loc c).data = Wire.put two (3881+8*i) whole := rfl
  have lt : i < 64 := off
  have cap := im.fits
  have size : mask.length = 8 := width ..
  have part : (data c).length = 60 := length c
  have w : whole.length = 8 := width ..
  have n1 : one.length = 4393 := (overwrite raw.data mask 33 (by omega)).1.trans sz
  have n2 : two.length = 4393 := (overwrite one (data c) (41+60*i) (by omega)).1.trans n1
  have n3 : (Wire.put two (3881+8*i) whole).length = 4393 :=
    (overwrite two whole (3881+8*i) (by omega)).1.trans n2
  have b : (a+33).toNat = a.toNat+33 := u64_add_ofNat_toNat_noWrap (k := 33) (by omega)
  obtain ⟨pc,endCell,pw,endWord⟩ := TickCell.room im sz lt
  have mid : Output.Span t (a+UInt64.ofNat (41+60*i)) (data c) := by
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc]
    exact payload h (by change (ptr a i).toNat+60 ≤ _;omega)
  have last : Output.Span t (a+UInt64.ofNat (3881+8*i)) whole := by
    rw [UInt64.ofNat_add,UInt64.ofNat_mul]
    exact Output.word64 h.whole
  rw [fin]
  refine ⟨by omega,?_⟩
  · intro j fit
    refine slice (by omega) ?_ last fit
    intro inside outWhole
    refine slice (by omega) ?_ mid inside
    intro prev outCell
    refine slice (i := 33) (ys := mask) (by omega) ?_ (Output.word64 h.mask) prev
    intro lo outMask
    have pos : (a+UInt64.ofNat j).toNat = a.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    have apart : outside a i (a+UInt64.ofNat j) := by
      unfold outside inSpanNat
      omega
    exact (h.keep _ apart).trans ((before _ (by omega) apart).trans (im.data j lo))

end Program.TickPatch
