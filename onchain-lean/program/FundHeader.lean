import FundHeaderData

namespace Program.FundHeader
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents WideMemory Epoch FundingWire FundSpec FundSettlement FundFinalPlan FundChunk FundHeaderData

def write (m p clk old stop now : Ptr) : SolanaM Unit := do
  beginEvent p
  let e := p+16
  storeU32 e 9 (← loadU32 m 42)
  storeU64 e 13 old
  storeU64 e 21 stop
  storeU64 e 29 (← loadU64 clk 0)
  storeU64 e 37 now

def data (p : Ptr) (c : RiskWire.Clock) (m a : Raw) :=
  EventBuffer.descriptor p 240 ++ header c m a

theorem atOffset (p : Ptr) (n : Nat) :
    p+16+UInt64.ofNat n = p+UInt64.ofNat (16+n) := (FundObservation.add p 16 n).symm

theorem run {s : SvmState} {mp p clk old stop now : Ptr} {c : RiskWire.Clock} {m a : Raw}
    (im : BytesAt s mp m.data) (len : 46 ≤ m.data.length)
    (hi : p.toNat+256 ≤ mp.toNat) (lo : p.toNat+256 ≤ clk.toNat)
    (top : clk.toNat+40 ≤ 2^64) (clock : ObserveTime.Values s clk c)
    (time : now.toBitVec.toInt = c.time)
    (pair : encode 8 old.toNat ++ encode 8 stop.toNat = field a 197 16) :
    ∃ t, write mp p clk old stop now s = .ok () t ∧ Chunk s t p 61 (data p c m a) := by
  let e := p+16
  have addr : e.toNat = p.toNat+16 := u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  have fit : e.toNat+208 ≤ 2^64 := by omega
  have p9 : (e+9).toNat = e.toNat+9 := FundObservation.pos fit 9
  have p13 : (e+13).toNat = e.toNat+13 := FundObservation.pos fit 13
  have p21 : (e+21).toNat = e.toNat+21 := FundObservation.pos fit 21
  have p29 : (e+29).toNat = e.toNat+29 := FundObservation.pos fit 29
  have p37 : (e+37).toNat = e.toNat+37 := FundObservation.pos fit 37
  obtain ⟨u,op,one⟩ := start s p (by omega)
  let v := u.writeU32 (e+9) (u.readU32 (mp+42))
  let w := v.writeU64 (e+13) old
  let z := w.writeU64 (e+21) stop
  let t := z.writeU64 (e+29) (z.readU64 clk)
  have two := one.join (FundChunk.small u (e+9) (u.readU32 (mp+42)) (by omega))
    (atOffset p 9) (by omega)
  have three := two.join (FundChunk.word v (e+13) old (by omega)) (atOffset p 13) (by omega)
  have four := three.join (FundChunk.word w (e+21) stop (by omega)) (atOffset p 21) (by omega)
  have five := four.join (FundChunk.word z (e+29) (z.readU64 clk) (by omega)) (atOffset p 29) (by omega)
  have out := five.join (FundChunk.word t (e+37) now (by omega)) (atOffset p 37) (by omega)
  have mid := market (one.keep im (.inl (by omega))) len
  have slot : (z.readU64 clk).toNat = c.slot := by
    have same : z.readU64 clk = s.readU64 clk := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      intro j low _
      exact four.frame j (by unfold inSpanNat;omega)
    rw [same,clock.slot]
  have step : write mp p clk old stop now s = .ok () (t.writeU64 (e+37) now) := by
    apply (bind_ok_iff ..).mpr
    refine ⟨(),u,op,?_⟩
    simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
      storeU32,rawStoreU32,storeU64,rawStoreU64,UInt64.add_zero]
    rfl
  refine ⟨_,step,?_⟩
  rw [mid,slot,FundRoll.encodeTime _ _ time] at out
  unfold data header
  rw [← pair]
  simp only [List.append_assoc] at out ⊢
  exact out

end Program.FundHeader
