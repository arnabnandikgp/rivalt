import WideValue

namespace Program.WideMemory
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents

def value (s : SvmState) (p : Ptr) := WideValue.join (s.readU64 p) (s.readU64 (p+8))
def Fits (p : Ptr) := p.toNat+16 ≤ 2^64
def Apart (p q : Ptr) := p.toNat+16 ≤ q.toNat ∨ q.toNat+16 ≤ p.toNat
def Outside (p x : Ptr) := ¬ inSpanNat p 16 x

structure Stored (s t : SvmState) (p : Ptr) (v : Nat) : Prop where
  eq : value t p = v
  keep : ∀ x : Ptr, Outside p x → t.mem x = s.mem x
  level : t.stackSp = s.stackSp
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {p q : Ptr} {v w : Nat}

theorem size (s : SvmState) (p : Ptr) : value s p < 2^128 := WideValue.bound ..

theorem read {xs : Bytes} (b : BytesAt s p xs) (i : Nat) (room : i+16 ≤ xs.length) :
    value s (p+UInt64.ofNat i) = Wire.read xs i 16 := by
  rw [ObservePrice.wide b i room,UInt64.ofNat_add,← UInt64.add_assoc]
  rfl

theorem bytes (s : SvmState) (p : Ptr) (fit : Fits p) : BytesAt s p (encode 16 (value s p)) := by
  let xs := encode 8 (s.readU64 p).toNat ++ encode 8 (s.readU64 (p+8)).toNat
  have len : xs.length = 16 := by simp [xs,width]
  have im : BytesAt s p xs := ⟨by rw [len];exact fit,Output.join (n := 8) (width ..)
    (Output.word64 rfl) (Output.word64 rfl)⟩
  have eq := read im 0 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by omega : xs.length ≤ 16)] at eq
  have back := (Output.recover xs).2
  rw [len] at back
  rw [eq,back];exact im

theorem unchanged (fit : Fits p)
    (keep : ∀ x : Ptr, p.toNat ≤ x.toNat → x.toNat < p.toNat+16 → t.mem x = s.mem x) :
    value t p = value s p := by
  unfold Fits at fit
  have pos : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have lo : t.readU64 p = s.readU64 p := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro x l h;exact keep _ (by omega) (by omega)
  have hi : t.readU64 (p+8) = s.readU64 (p+8) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro x l h;exact keep _ (by omega) (by omega)
  rw [value,lo,hi];rfl

theorem Stored.other (a : Stored s t p v) (fit : Fits q) (apart : Apart p q) :
    value t q = value s q := by
  apply unchanged fit
  intro x l h
  exact a.keep _ (by unfold Outside inSpanNat;unfold Apart at apart;omega)

theorem Stored.append (a : Stored s t p v) (b : Stored t u p w) : Stored s u p w :=
  ⟨b.eq,fun x h => (b.keep x h).trans (a.keep x h),b.level.trans a.level,b.quiet.trans a.quiet⟩

def put (s : SvmState) (p lo hi : Ptr) := (s.writeU64 p lo).writeU64 (p+8) hi

theorem set (s : SvmState) (p lo hi : Ptr) (fit : Fits p) :
    Wide.set p lo hi s = .ok () (put s p lo hi) ∧ Stored s (put s p lo hi) p (WideValue.join lo hi) := by
  unfold Fits at fit
  have pos : (p+8).toNat = p.toNat+8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  refine ⟨?_,?_,?_,rfl,rfl⟩
  · simp only [Wide.set,Bind.bind,SolanaM.bind,storeU64,rawStoreU64,UInt64.add_zero,put]
  · rw [value,put,MemBytes.readU64_writeU64_disj _ _ _ _ (by omega) (by omega) (by omega),
      SvmState.readU64_writeU64_same,SvmState.readU64_writeU64_same]
  · intro x no
    unfold Outside inSpanNat at no
    rw [put,MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]

end Program.WideMemory
