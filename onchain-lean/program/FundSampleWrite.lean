import FundWrite

namespace Program.FundSampleWrite
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents StoreImage ObserveWrite CreateMarginStore FundWrite

def write (x i q seq now : Ptr) : SolanaM Unit := do
  storeU64 x 50 seq
  storeU64 x 58 now
  Wide.copy (x+66) q
  Wide.copy (x+82) (q+48)
  storeU32 x 98 (← loadU32 q 64)
  memcpy (x+102) (i+24) 16
  memcpy (x+118) (i+136) 32

def fields (ix : Bytes) (seq now : UInt64) (rate integral covered : Nat) :=
  encode 8 seq.toNat ++ encode 8 now.toNat ++ encode 16 rate ++ encode 16 integral ++
    encode 4 covered ++ (ix.drop 24).take 16 ++ ix.drop 136

def record (a : Raw) (ix : Bytes) (seq now : UInt64) (rate integral covered : Nat) :=
  {a with data := Wire.put a.data 50 (fields ix seq now rate integral covered)}

structure Input (s : SvmState) (x i q : Ptr) (a : Raw) (ix : Bytes)
    (rate integral covered : Nat) : Prop where
  acc : BytesAt s x a.data
  instruction : BytesAt s i ix
  len : a.data.length = 150
  size : ix.length = 168
  lower : q.toNat+80 ≤ x.toNat
  upper : x.toNat+150 ≤ i.toNat
  rateWord : WideMemory.value s q = rate
  sum : WideMemory.value s (q+48) = integral
  count : (s.readU32 (q+64)).toNat = covered

variable {s : SvmState} {x i q : Ptr} {a : Raw} {ix : Bytes} {rate integral covered : Nat}

theorem run (h : Input s x i q a ix rate integral covered) (seq now : Ptr) :
    ∃ t, write x i q seq now s = .ok () t ∧
      Block 150 s t x (record a ix seq now rate integral covered).data ∧ t.stackSp = s.stackSp := by
  have front := h.lower
  have back := h.upper
  have lim := i.toNat_lt
  have top := h.instruction.fits
  have n := h.size
  have sz := h.len
  have qa : (q+48).toNat = q.toNat+48 := u64_add_ofNat_toNat_noWrap (k := 48) (by omega)
  have qb : (q+64).toNat = q.toNat+64 := u64_add_ofNat_toNat_noWrap (k := 64) (by omega)
  have ia : (i+24).toNat = i.toNat+24 := u64_add_ofNat_toNat_noWrap (k := 24) (by omega)
  have ib : (i+136).toNat = i.toNat+136 := u64_add_ofNat_toNat_noWrap (k := 136) (by omega)
  have b := initial h.acc sz
  have b1 := next b 50 seq (by decide)
  have b2 := next b1 58 now (by decide)
  obtain ⟨u,op1,b3,sp1⟩ := pair b2 rate h.rateWord (by unfold WideMemory.Fits;omega)
    (.inr (by omega)) 66 (by decide)
  obtain ⟨v,op2,b4,sp2⟩ := pair b3 integral h.sum (by unfold WideMemory.Fits;omega)
    (.inr (by omega)) 82 (by decide)
  have b5 := small b4 covered h.count (by omega) (.inr (by omega)) 98 (by decide)
  have obs : BytesAt s (i+24) ((ix.drop 24).take 16) := by
    refine ⟨by simp;omega,?_⟩
    apply Output.slice h.instruction 24 16
    intro j _
    rw [UInt64.add_assoc,UInt64.ofNat_add];rfl
  have dig : BytesAt s (i+136) (ix.drop 136) := by
    have trim : (ix.drop 136).take 32 = ix.drop 136 := List.take_of_length_le (by simp;omega)
    refine ⟨by simp;omega,?_⟩
    rw [← trim]
    apply Output.slice h.instruction 136 32
    intro j _
    rw [UInt64.add_assoc,UInt64.ofNat_add];rfl
  obtain ⟨op3,b6⟩ := b5.copy obs 102 16 (by simp [n]) (by decide) (by decide) (.inl (by omega))
  obtain ⟨op4,b7⟩ := b6.copy dig 118 32 (by simp [n]) (by decide) (by decide) (.inl (by omega))
  rw [ObserveProject.adjacent _ _ _ 50 58 (by rw [width]) (by omega),
    ObserveProject.adjacent _ _ _ 50 66 (by simp [width]) (by omega),
    ObserveProject.adjacent _ _ _ 50 82 (by simp [width]) (by omega),
    ObserveProject.adjacent _ _ _ 50 98 (by simp [width]) (by omega),
    ObserveProject.adjacent _ _ _ 50 102 (by simp [width]) (by omega),
    ObserveProject.adjacent _ _ _ 50 118 (by simp [width,n]) (by omega)] at b7
  refine ⟨_,?_,b7,sp2.trans sp1⟩
  unfold write
  refine (bind_ok_iff ..).mpr ⟨(),s.writeU64 (x+50) seq,rfl,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),(s.writeU64 (x+50) seq).writeU64 (x+58) now,rfl,?_⟩
  refine (bind_ok_iff ..).mpr ⟨(),_,op1,(bind_ok_iff ..).mpr ⟨(),_,op2,?_⟩⟩
  refine (bind_ok_iff ..).mpr ⟨v.readU32 (q+64),v,rfl,?_⟩
  exact (bind_ok_iff ..).mpr ⟨(),v.writeU32 (x+98) (v.readU32 (q+64)),rfl,
    (bind_ok_iff ..).mpr ⟨(),_,op3,op4⟩⟩

end Program.FundSampleWrite
