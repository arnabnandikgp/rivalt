import FundSampleHost

namespace Program.FundSampleFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Epoch FundingWire FundSampleData FundBuffer

structure Pointers (r m a f x i q : Ptr) : Prop where
  reporter : (AccountView.keyPtr r).toNat+32 ≤ x.toNat
  market : m.toNat+83 ≤ x.toNat
  risk : a.toNat+243 ≤ x.toNat
  fund : f.toNat+283 ≤ x.toNat
  acc : x.toNat+150 ≤ i.toNat
  below : q.toNat+80 ≤ x.toNat

structure Data (s : SvmState) (r m a f x i : Ptr) (rep terms risk fund prev : Raw)
    (ix : Bytes) : Prop where
  reporter : Source s (AccountView.keyPtr r) (asBytes rep.account.key)
  market : Source s m terms.data
  riskImage : Source s a risk.data
  fundImage : Source s f fund.data
  acc : Source s x prev.data
  instruction : Source s i ix
  lenM : terms.data.length = 83
  lenA : risk.data.length = 243
  lenF : fund.data.length = 283
  lenX : prev.data.length = 150
  lenI : ix.length = 168

structure Fields (s : SvmState) (q : Ptr) (c : RiskWire.Clock) (p : Quotient) (y : Int × Nat) : Prop where
  rate : WideMemory.value s q = WideDivide.pack p.ticks
  rem : WideMemory.value s (q+16) = WideDivide.pack p.remainder
  den : WideMemory.value s (q+32) = p.denominator
  sum : WideMemory.value s (q+48) = WideDivide.pack y.1
  coverage : (s.readU32 (q+64)).toNat = y.2
  slot : (s.readU64 (q+72)).toNat = c.slot

variable {s t : SvmState} {r m a f x i q : Ptr} {rep terms risk fund prev z : Raw}
    {ix : Bytes} {c : RiskWire.Clock} {p : Quotient} {y : Int × Nat}

theorem Fields.rateBytes (h : Fields s q c p y) (above : s.stackSp.toNat ≤ q.toNat)
    (fit : q.toNat+80 ≤ 2^64) : Source s q (fraction p) := by
  have t : (q+16).toNat = q.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have w : (q+32).toNat = q.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have a0 := WideMemory.bytes s q (by unfold WideMemory.Fits;omega)
  have a1 := WideMemory.bytes s (q+16) (by unfold WideMemory.Fits;omega)
  have a2 := WideMemory.bytes s (q+32) (by unfold WideMemory.Fits;omega)
  rw [h.rate] at a0
  rw [h.rem] at a1
  rw [h.den] at a2
  refine ⟨⟨by simp [fraction,enc,width];omega,?_⟩,above⟩
  unfold fraction
  apply Output.join (n := 32) (by simp [enc,width]) _ a2.data
  exact Output.join (n := 16) (by simp [enc,width]) a0.data a1.data

theorem Fields.slotBytes (h : Fields s q c p y) (above : s.stackSp.toNat ≤ q.toNat)
    (fit : q.toNat+80 ≤ 2^64) : Source s (q+72) (encode 8 c.slot) := by
  have t : (q+72).toNat = q.toNat+72 := u64_add_ofNat_toNat_noWrap (k := 72) (by omega)
  exact ⟨⟨by rw [width];omega,Output.word64 h.slot⟩,by omega⟩

theorem move {ptr : Ptr} {data : Bytes} (h : ObserveWrite.Block 150 s t x z.data)
    (sp : t.stackSp = s.stackSp) (src : Source s ptr data)
    (sep : CreateMarginStore.Apart x ptr 150 data.length) :
    Source t ptr data := ⟨h.keep src.image sep,by rw [sp];exact src.above⟩

theorem emit (d : Data s r m a f x i rep terms risk fund prev ix) (h : Pointers r m a f x i q)
    (v : Fields s q c p y) (room : 328 ≤ s.stackSp.toNat) (above : s.stackSp.toNat ≤ q.toNat)
    (w : ObserveWrite.Block 150 s t x z.data) (level : t.stackSp = s.stackSp) :
    FundSampleEmit.Input t r m a f x i q rep terms risk fund z ix (encode 8 c.slot) (fraction p) := by
  have lo := h.below
  have fit := Nat.le_trans lo (Nat.le_of_lt x.toNat_lt)
  have endSlot : (q+72).toNat = q.toNat+72 := u64_add_ofNat_toNat_noWrap (k := 72) (by omega)
  exact ⟨move w level d.reporter (.inr (by simpa [asBytes,width] using h.reporter)),
    move w level d.market (.inr (by rw [d.lenM];exact h.market)),
    move w level d.riskImage (.inr (by rw [d.lenA];exact h.risk)),
    move w level d.fundImage (.inr (by rw [d.lenF];exact h.fund)),
    ⟨w.out.data,by rw [level];exact d.acc.above⟩,move w level d.instruction (.inl h.acc),
    move w level (v.slotBytes above fit) (.inr (by rw [width];omega)),
    move w level (v.rateBytes above fit) (.inr (by simp [fraction,enc,width];omega)),
    d.lenM,d.lenA,d.lenF,w.full,d.lenI,width ..,by simp [fraction,enc,width],by rw [level];exact room⟩

end Program.FundSampleFrame
