import FundInterval

namespace Program.FundIntegral
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundSpec FundInterval

structure Previous (s : SvmState) (x : Ptr) (a : Acc) : Prop where
  seq : s.readU64 (x+50) = a.seq
  accepted : (s.readU64 (x+58)).toBitVec.toInt = a.accepted
  rate : FundSigned.signed (value s (x+66)) = a.rate
  integral : FundSigned.signed (value s (x+82)) = a.integral
  covered : (s.readU32 (x+98)).toNat = a.covered
  room : x.toNat+150 ≤ 2^64

structure Result (s t : SvmState) (out : Ptr) (y : Int × Nat) : Prop where
  integral : value t out = WideDivide.pack y.1
  covered : (t.readU32 (out+16)).toNat = y.2
  keep : ∀ p : Ptr, s.stackSp.toNat ≤ p.toNat → ¬ inSpanNat out 20 p → t.mem p = s.mem p
  level : t.stackSp = s.stackSp ∨ t.stackSp = s.stackSp-32
  quiet : traceOf t = traceOf s

variable {s t u : SvmState} {x out : Ptr} {a : Acc} {r : Raw}

theorem previous (im : BytesAt s x r.data) (sz : r.data.length = 150) :
    Previous s x (FundingWire.acc r) := by
  have lim := im.fits
  rw [sz] at lim
  exact ⟨OwnerRead.wordAt im 50 (by omega),OwnerDelegate.signedRead (read64 im 58 (by omega)),
    FundSigned.decode im 66 (by omega),FundSigned.decode im 82 (by omega),read32 im 98 (by omega),lim⟩

theorem Previous.integralWord (h : Previous s x a) :
    value s (x+82) = WideDivide.pack a.integral := by
  rw [← h.integral,FundSigned.valid _ (size ..)]

theorem Previous.rateWord (h : Previous s x a) :
    value s (x+66) = WideDivide.pack a.rate := by
  rw [← h.rate,FundSigned.valid _ (size ..)]

theorem Previous.zero (h : Previous s x a) :
    value s (x+82) = 0 ↔ a.integral = 0 := by
  constructor
  · intro z
    rw [← h.integral,z];rfl
  · intro z
    rw [h.integralWord,z];rfl

theorem finish (s : SvmState) (room : out.toNat+20 ≤ 2^64)
    {y : Int × Nat} (eq : value s out = WideDivide.pack y.1)
    {w : UInt32} (n : w.toNat = y.2) :
    ∃ t, storeU32 out 16 w s = .ok () t ∧ Result s t out y := by
  have pos : (out+16).toNat = out.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  refine ⟨s.writeU32 (out+16) w,rfl,?_,?_,?_,.inl rfl,rfl⟩
  · refine Eq.trans (unchanged (p := out) (by unfold Fits;omega) ?_) eq
    intro p lo hi
    exact MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)
  · rw [MemBytes.readU32_writeU32_self,n]
  · intro p _ outside
    unfold inSpanNat at outside
    exact MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega)

theorem write {y : Int × Nat} (w : Stored s t out (WideDivide.pack y.1))
    (room : out.toNat+20 ≤ 2^64) (k : UInt32) (n : k.toNat = y.2) :
    ∃ u, storeU32 out 16 k t = .ok () u ∧ Result s u out y := by
  obtain ⟨u,op,r⟩ := finish t room w.eq n
  refine ⟨u,op,r.integral,r.covered,?_,?_,r.quiet.trans w.quiet⟩
  · intro p above no
    have keep := r.keep p (by rw [w.level];exact above) no
    exact keep.trans (w.keep p (by unfold inSpanNat at no;unfold Outside inSpanNat;omega))
  · rw [← w.level]
    exact r.level

end Program.FundIntegral
