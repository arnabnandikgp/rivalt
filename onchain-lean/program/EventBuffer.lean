import OwnerTriple

namespace Program.EventBuffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerEvents OwnerImage

/-! A descriptor and its event grow in order in a bounded scratch buffer.
Only the original input may supply public keys and amount fields. -/

structure Sized (cap : Nat) (s t : SvmState) (p : Ptr) (xs : Bytes) : Prop where
  room : p.toNat + cap ≤ s.stackSp.toNat
  bytes : Output.Span t p xs
  keeps : ∀ x : Ptr, s.stackSp.toNat ≤ x.toNat → t.mem x = s.mem x
  trace : traceOf t = traceOf s

abbrev Built := Sized 200

theorem startAt (cap : Nat) (s : SvmState) (p : Ptr) (room : p.toNat + cap ≤ s.stackSp.toNat) :
    Sized cap s {s with stackSp := p} p [] :=
  ⟨room,by intro i h; simp at h,fun _ _ => rfl,rfl⟩

theorem start (s : SvmState) (p : Ptr) (room : p.toNat + 200 ≤ s.stackSp.toNat) :
    Built s {s with stackSp := p} p [] := startAt 200 s p room

theorem extend {cap : Nat} {s t u : SvmState} {p dst : Ptr} {xs ys : Bytes}
    (b : Sized cap s t p xs) (atEnd : dst = p + UInt64.ofNat xs.length)
    (size : xs.length + ys.length ≤ cap) (pos : 0 < ys.length)
    (data : Output.Span u dst ys)
    (keep : ∀ x, ¬inSpanNat dst ys.length x → u.mem x = t.mem x)
    (quiet : traceOf u = traceOf t) : Sized cap s u p (xs ++ ys) := by
  have room := b.room
  have top := s.stackSp.toNat_lt
  have d : dst.toNat = p.toNat + xs.length := by
    rw [atEnd]; exact u64_add_ofNat_toNat_noWrap (by omega)
  refine ⟨room,Output.join rfl ?_ (by rw [← atEnd]; exact data),?_,quiet.trans b.trace⟩
  · intro i hi
    have off : (p+UInt64.ofNat i).toNat = p.toNat + i := u64_add_ofNat_toNat_noWrap (by omega)
    rw [keep _ (by unfold inSpanNat; omega),b.bytes]
  · intro x hx
    rw [keep _ (by unfold inSpanNat; omega),b.keeps _ hx]

theorem wide {cap : Nat} {s t : SvmState} {p : Ptr} {xs : Bytes} (b : Sized cap s t p xs)
    (dst v : Ptr) (atEnd : dst = p + UInt64.ofNat xs.length)
    (size : xs.length + 8 ≤ cap) :
    Sized cap s (t.writeU64 dst v) p (xs ++ encode 8 v.toNat) := by
  have room := b.room
  have top := s.stackSp.toNat_lt
  have d : dst.toNat = p.toNat+xs.length := by
    rw [atEnd]; exact u64_add_ofNat_toNat_noWrap (by omega)
  apply extend b atEnd (by rw [width];exact size) (by rw [width];decide)
  · exact Output.word64 (by rw [SvmState.readU64_writeU64_same])
  · intro x no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

theorem single {cap : Nat} {s t : SvmState} {p : Ptr} {xs : Bytes} (b : Sized cap s t p xs)
    (dst : Ptr) (v : UInt8) (atEnd : dst = p + UInt64.ofNat xs.length)
    (size : xs.length + 1 ≤ cap) :
    Sized cap s (t.writeU8 dst v) p (xs ++ [v]) := by
  apply extend (ys := [v]) b atEnd size (by simp)
  · intro i hi
    have zero : i = 0 := by simp at hi; omega
    subst i
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero]
    exact MemBytes.readU8_writeU8_self _ _ _
  · intro x no
    apply MemBytes.writeU8_mem_outside
    rintro rfl
    simp [inSpanNat] at no
  · rfl

theorem half {cap : Nat} {s t : SvmState} {p : Ptr} {xs : Bytes} (b : Sized cap s t p xs)
    (dst : Ptr) (v : UInt16) (atEnd : dst = p + UInt64.ofNat xs.length)
    (size : xs.length + 2 ≤ cap) :
    Sized cap s (t.writeU16 dst v) p (xs ++ encode 2 v.toNat) := by
  have room := b.room
  have top := s.stackSp.toNat_lt
  have d : dst.toNat = p.toNat+xs.length := by
    rw [atEnd]; exact u64_add_ofNat_toNat_noWrap (by omega)
  apply extend b atEnd (by rw [width];exact size) (by rw [width];decide)
  · intro j hj
    have lt : j < 2 := by simpa only [width] using hj
    rw [OwnerImage.encodedByte,← MemBytes.readU16_mem_byte _ _ lt,readU16_writeU16_same,
      ← UInt8.toNat_inj,UInt16.toNat_toUInt8,UInt16.toNat_shiftRight,UInt16.toNat_ofNat',
      UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega : 8*j < 2^16),
      Nat.mod_eq_of_lt (by omega : 8*j < 16)]
  · intro x no
    rw [width] at no
    unfold inSpanNat at no
    exact MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega)
  · rfl

theorem copyAt {cap : Nat} {s t : SvmState} {p src : Ptr} {xs ys : Bytes}
    (b : Sized cap s t p xs) (input : BytesAt s src ys) (after : s.stackSp.toNat ≤ src.toNat)
    (dst n : Ptr) (atEnd : dst = p + UInt64.ofNat xs.length)
    (len : ys.length = n.toNat) (pos : 0 < n.toNat) (size : xs.length + n.toNat ≤ cap) :
    memcpy dst src n t = .ok () (OwnerBytes.afterCopy t dst src n) ∧
    Sized cap s (OwnerBytes.afterCopy t dst src n) p (xs ++ ys) := by
  have room := b.room
  have top := s.stackSp.toNat_lt
  have d : dst.toNat = p.toNat+xs.length := by
    rw [atEnd]; exact u64_add_ofNat_toNat_noWrap (by omega)
  have bound := input.fits
  have layout : OwnerBytes.Span dst src n := ⟨by omega,by omega,.inl (by omega)⟩
  refine ⟨OwnerBytes.copyStep _ _ _ _ layout,?_⟩
  apply extend b atEnd (by rw [len];exact size) (by omega)
  · intro j hj
    have off : (src+UInt64.ofNat j).toNat = src.toNat+j := u64_add_ofNat_toNat_noWrap (by omega)
    rw [OwnerBytes.inside _ _ _ n j (by omega),b.keeps _ (by omega),input.data]
  · intro x no
    rw [len] at no
    exact OwnerBytes.outside _ _ _ _ layout _ no
  · rfl

theorem copy {s t : SvmState} {p src : Ptr} {xs : Bytes} {k : Key}
    (b : Built s t p xs) (input : Address.Stored s src k)
    (dst : Ptr) (atEnd : dst = p + UInt64.ofNat xs.length) (size : xs.length + 32 ≤ 200) :
    memcpy dst src 32 t = .ok () (OwnerBytes.afterCopy t dst src 32) ∧
    Built s (OwnerBytes.afterCopy t dst src 32) p (xs ++ encode 32 k.toNat) := by
  exact copyAt b input.bytes input.above dst 32 atEnd (by rw [width];rfl) (by decide) size

theorem read {s : SvmState} {p : Ptr} {xs : Bytes} (data : Output.Span s p xs) :
    s.readBytes p xs.length = xs := by
  induction xs generalizing p with
  | nil => rfl
  | cons b bs ih =>
    have h := data 0 (by simp)
    simp only [List.getElem_cons_zero,show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at h
    rw [List.length_cons,SvmState.readBytes,SvmState.readU8,h,ih]
    intro j hj
    have k := data (j+1) (by simp;omega)
    rw [List.getElem_cons_succ] at k
    rw [UInt64.add_assoc,show (1:UInt64) = UInt64.ofNat 1 by rfl,
      ← UInt64.ofNat_add,Nat.add_comm 1 j]
    exact k

theorem appendRead (s : SvmState) (p : Ptr) (xs ys : Bytes) (b : Output.Span s p (xs ++ ys)) :
    Output.Span s p xs ∧ Output.Span s (p+UInt64.ofNat xs.length) ys := by
  constructor
  · intro j hj
    rw [b j (by simp;omega),List.getElem_append_left hj]
  · intro j hj
    rw [UInt64.add_assoc,← UInt64.ofNat_add,b _ (by simp;omega),
      List.getElem_append_right (by omega)]
    simp

theorem original {cap : Nat} {s t : SvmState} {p : Ptr} {xs : Bytes} (b : Sized cap s t p xs)
    (a : Ptr) (above : s.stackSp.toNat ≤ a.toNat) (fits : a.toNat + 8 ≤ 2^64) :
    t.readU64 a = s.readU64 a := by
  apply MemBytes.readU64_of_mem_eq fits
  intro x le _
  exact b.keeps x (by omega)

def description (p : Ptr) := encode 8 (p+16).toNat ++ encode 8 178

def descriptor (p n : Ptr) := encode 8 (p+16).toNat ++ encode 8 n.toNat

theorem finishAt {cap : Nat} (len : Ptr) (space : 16 ≤ cap) {s t : SvmState} {p : Ptr} {xs : Bytes}
    (b : Sized cap s t p (descriptor p len ++ xs)) (size : xs.length = len.toNat) :
    sysLogData p 1 t = .ok () (OwnerTriple.logged t [xs]) := by
  obtain ⟨desc,data⟩ := appendRead _ _ _ _ b.bytes
  obtain ⟨ptr,n⟩ := appendRead _ _ _ _ desc
  rw [width] at n
  have base : (descriptor p len).length = 16 := by
    simp only [descriptor,List.length_append,width]
  rw [base] at data
  have room := b.room
  have bound := s.stackSp.toNat_lt
  have addr : s.stackSp.toNat < 2^64 := bound
  have get (a x : Ptr) (img : Output.Span t a (encode 8 x.toNat))
      (fit : a.toNat+8 ≤ 2^64) : t.readU64 a = x := by
    have r := read64 (s := t) (p := a) (xs := encode 8 x.toNat)
      ⟨by rw [width];exact fit,img⟩ 0 (by rw [width];decide)
    rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
      List.take_of_length_le (by rw [width]; exact Nat.le_refl _),roundTrip _ _ x.toNat_lt] at r
    exact UInt64.toNat_inj.mp r
  have left := get p (p+16) ptr (by omega)
  have right : t.readU64 (p+8) = len := get (p+8) len n (by
    have off : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
    omega)
  have result : t.readBytes (p+16) len.toNat = xs := by
    rw [← size]
    exact read data
  simp only [sysLogData,show (1:Ptr).toNat = 1 by rfl,LogData.fields,left,right,
    result]
  rfl

theorem finish {s t : SvmState} {p : Ptr} {xs : Bytes}
    (b : Built s t p (description p ++ xs)) (size : xs.length = 178) :
    sysLogData p 1 t = .ok () (OwnerTriple.logged t [xs]) := by
  exact finishAt 178 (by decide) b size

structure Layout (s : SvmState) : Prop where
  room : 240 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0

theorem clockAt {cap : Nat} {s t : SvmState} {xs : Bytes}
    (room : cap+40 < s.stackSp.toNat) (under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (aligned : s.stackSp.toNat % 8 = 0) (multiple : cap % 8 = 0) (minSize : 104 ≤ cap)
    (b : Sized cap s t t.stackSp xs)
    (level : t.stackSp.toNat + cap = s.stackSp.toNat) (size : xs.length ≤ cap) :
    getClockSlot t = .ok s.slot (OwnerClock.stamp t) ∧
      Sized cap s (OwnerClock.stamp t) t.stackSp xs := by
  let outer := {s with stackSp := t.stackSp+104}
  have offset : outer.stackSp.toNat = t.stackSp.toNat+104 := by
    have := s.stackSp.toNat_lt
    exact u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have enough : OwnerClock.Aligned outer := ⟨by omega,by omega,by omega⟩
  obtain ⟨call,frame,silent,_⟩ := OwnerClock.timestamp enough offset.symm
  have slot : t.slot = s.slot := congrArg (fun q => q.2.1) b.trace
  refine ⟨?_,⟨b.room,?_,fun x h => (frame.keep _ (by omega)).trans (b.keeps x h),silent.trans b.trace⟩⟩
  · have val : (OwnerClock.stamp t).readU64 (OwnerClock.buffer t) = t.slot := by
      let p := OwnerClock.buffer t
      have pos : p.toNat+40 = t.stackSp.toNat := by
        unfold p OwnerClock.buffer
        rw [u64_sub_toNat_noWrap (by change 40 ≤ _; omega),show (40:Ptr).toNat = 40 by rfl]
        omega
      have := s.stackSp.toNat_lt
      have next (u : SvmState) (v off : Ptr) (lo : 8 ≤ off.toNat) (hi : off.toNat ≤ 32) :
          (u.writeU64 (p+off) v).readU64 p = u.readU64 p := by
        have shift : (p+off).toNat = p.toNat+off.toNat := u64_add_toNat_noWrap (by omega)
        apply MemBytes.readU64_of_mem_eq (by omega)
        intro x h k
        exact MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)
      unfold OwnerClock.stamp
      rw [next _ _ 32 (by decide) (by decide),next _ _ 24 (by decide) (by decide),
        next _ _ 16 (by decide) (by decide),next _ _ 8 (by decide) (by decide),
        SvmState.readU64_writeU64_same]
    have alloc : stackAlloc 40 t = .ok (OwnerClock.buffer t) {t with stackSp := OwnerClock.buffer t} := rfl
    simp only [getClockSlot,Bind.bind,SolanaM.bind,alloc,call,
      SolanaM.require,beq_self_eq_true,ite_true,SolanaM.pure,rawLoadU64,val]
    rw [slot]
  · intro j hj
    have := s.stackSp.toNat_lt
    have pos : (t.stackSp+UInt64.ofNat j).toNat = t.stackSp.toNat+j :=
      u64_add_ofNat_toNat_noWrap (by omega)
    rw [frame.keep _ (by omega),b.bytes]

theorem clock {s t : SvmState} {xs : Bytes}
    (layout : Layout s) (b : Built s t t.stackSp xs)
    (level : t.stackSp.toNat + 200 = s.stackSp.toNat) (size : xs.length ≤ 200) :
    getClockSlot t = .ok s.slot (OwnerClock.stamp t) ∧
      Built s (OwnerClock.stamp t) t.stackSp xs := by
  exact clockAt (cap := 200) layout.room layout.below layout.aligned (by decide) (by decide)
    b level size

end Program.EventBuffer
