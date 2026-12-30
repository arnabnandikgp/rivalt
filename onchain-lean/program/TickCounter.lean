import TickMaskWrite

namespace Program.TickCounter
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage WideMemory TickCell
open TickPatch TickAdjust

/-! The two counter stores precede the bitmap operation. The generation,
three coefficients and the entire member are still their input values. -/
def update (a p atWhole off : Ptr) (n : UInt32) (whole : Ptr) (add clear : Bool) : SolanaM Unit := do
  storeU32 p 0 n
  storeU64 atWhole 0 whole
  TickMaskWrite.write a off add clear

def unchanged (a : Ptr) (i : Nat) (j : Ptr) :=
  ¬ inSpanNat (a+33) 8 j ∧ ¬ inSpanNat (ptr a i) 4 j ∧ ¬ inSpanNat (wholeAt a i) 8 j

structure Effect (s t : SvmState) (a : Ptr) (i : Nat) (n : UInt32) (whole : Ptr)
    (add clear : Bool) : Prop where
  mask : t.readU64 (a+33) = TickMaskWrite.change (s.readU64 (a+33)) (UInt64.ofNat i) add clear
  count : t.readU32 (ptr a i) = n
  funds : t.readU64 (wholeAt a i) = whole
  keep : ∀ j, unchanged a i j → t.mem j = s.mem j
  trace : OwnerEvents.traceOf t = OwnerEvents.traceOf s
  level : t.stackSp = s.stackSp

structure Layout (a : Ptr) (i : Nat) : Prop where
  mask : (a+33).toNat = a.toNat+33
  slot : (ptr a i).toNat = a.toNat+41+60*i
  whole : (wholeAt a i).toNat = a.toNat+3881+8*i
  endAt : a.toNat+4393 ≤ 2^64
  off : i < 64

variable {s t : SvmState} {a m : Ptr} {i : Nat} {raw : Raw}
    {n : UInt32} {whole : Ptr} {add clear : Bool}

theorem layout (im : BytesAt s a raw.data) (sz : raw.data.length = 4393) (off : i < 64) :
    Layout a i := by
  have cap := im.fits
  obtain ⟨pc,_,pw,_⟩ := room im sz off
  exact ⟨u64_add_ofNat_toNat_noWrap (k := 33) (by omega),pc,pw,by omega,off⟩

theorem run (lay : Layout a i) (s : SvmState) (n : UInt32) (whole : Ptr) (add clear : Bool) :
    ∃ t, update a (ptr a i) (wholeAt a i) (UInt64.ofNat i) n whole add clear s = .ok () t ∧
      Effect s t a i n whole add clear := by
  obtain ⟨mask,slot,word,cap,off⟩ := lay
  let x := s.writeU32 (ptr a i) n
  let y := x.writeU64 (wholeAt a i) whole
  have count : storeU32 (ptr a i) 0 n s = .ok () x := by
    simp only [storeU32,rawStoreU32,UInt64.add_zero,x]
  have put : storeU64 (wholeAt a i) 0 whole x = .ok () y := by
    simp only [storeU64,rawStoreU64,UInt64.add_zero,y]
  obtain ⟨t,op,result,frame,trace,level⟩ := TickMaskWrite.updated y a (UInt64.ofNat i) add clear (by omega)
  refine ⟨t,?_,⟨?_,?_,?_,?_,trace,level⟩⟩
  · rw [update,CollectSequence.bind count,CollectSequence.bind put,op]
  · rw [result]
    unfold y x
    rw [MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega)]
  · have same : t.readU32 (ptr a i) = y.readU32 (ptr a i) :=
      MemBytes.readU32_of_mem_eq (by omega) (fun j lo _ => frame j (by unfold inSpanNat;omega))
    rw [same]
    unfold y x
    rw [MemBytes.readU32_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU32_writeU32_self]
  · have same : t.readU64 (wholeAt a i) = y.readU64 (wholeAt a i) :=
      MemBytes.readU64_of_mem_eq (by omega) (fun j lo _ => frame j (by unfold inSpanNat;omega))
    rw [same]
    exact SvmState.readU64_writeU64_same ..
  · rintro j ⟨x0,x1,x2⟩
    rw [frame j x0]
    unfold y x
    unfold inSpanNat at x1 x2
    rw [MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)]

theorem fields {x : Venue.Tick.Member} {c : Venue.Tick.Cell} (lay : Layout a i)
    (eff : Effect s t a i n whole add clear) (sep : m.toNat+83 ≤ a.toNat)
    (mem : TickMemberActive.Fields s m x) (cell : Words s (ptr a i) c) :
    TickMemberActive.Fields t m x ∧ Words t (ptr a i) c ∧
      t.readU64 (ptr a i+4) = s.readU64 (ptr a i+4) := by
  obtain ⟨mask,slot,word,cap,off⟩ := lay
  have mid (p : Ptr) (lo : (ptr a i).toNat+4 ≤ p.toNat) (hi : p.toNat+16 ≤ (ptr a i).toNat+60) :
      value t p = value s p := WideMemory.unchanged (by unfold Fits;omega)
        (fun j ge lt => eff.keep j (by unfold unchanged inSpanNat;omega))
  have low (p : Ptr) (hi : p.toNat+16 ≤ a.toNat) : value t p = value s p :=
    WideMemory.unchanged (by unfold Fits;omega)
      (fun j ge lt => eff.keep j (by unfold unchanged inSpanNat;omega))
  have pos (j : Nat) (small : j ≤ 44) :
      (ptr a i+UInt64.ofNat j).toNat = (ptr a i).toNat+j :=
    u64_add_ofNat_toNat_noWrap (by omega)
  have below (j : Nat) (small : j ≤ 59) : (m+UInt64.ofNat j).toNat+16 ≤ a.toNat := by
    rw [u64_add_ofNat_toNat_noWrap (by omega)];omega
  refine ⟨⟨(low _ (below 27 (by decide))).trans mem.qty,
    (low _ (below 43 (by decide))).trans mem.weight,(low _ (below 59 (by decide))).trans mem.cash⟩,
    ⟨?_,?_,?_⟩,?_⟩
  · have eq : (ptr a i+12).toNat = _ := pos 12 (by decide)
    exact (mid _ (by omega) (by omega)).trans cell.qty
  · have eq : (ptr a i+28).toNat = _ := pos 28 (by decide)
    exact (mid _ (by omega) (by omega)).trans cell.wt
  · have eq : (ptr a i+44).toNat = _ := pos 44 (by decide)
    exact (mid _ (by omega) (by omega)).trans cell.funds
  · have eq : (ptr a i+4).toNat = _ := pos 4 (by decide)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => eff.keep j
      (by unfold unchanged inSpanNat;omega))

end Program.TickCounter
