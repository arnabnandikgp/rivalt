import TickCompute

namespace Program.TickLocate
open LeanSVM LeanSVM.Verify Venue WideMemory TickIndex TickScratch TickPage

/-! The program writes the 19-byte location prefix. Generation is
filled later from the selected cell. -/
def write (m : Ptr) (side : UInt8) (pg : Ptr) (off : UInt8) : SolanaM Unit := do
  storeU8 m 0 1
  storeU8 m 1 side
  storeU64 m 2 pg
  storeU8 m 10 off
  storeU64 m 11 1

def finish (m b : Ptr) (side : UInt8) : SolanaM Unit := do
  let lo ← loadU64 b 32
  let hi ← loadU64 b 40
  SolanaM.require (fits hi) 6021
  write m side (page lo hi) (offset lo)

def valid (loc : Venue.Tick.Location) := -(2^63) ≤ loc.page ∧ loc.page < 2^63

def put (s : SvmState) (m : Ptr) (loc : Venue.Tick.Location) : SvmState :=
  let a := (s.writeU8 m 1).writeU8 (m+1) loc.side
  let b := a.writeU64 (m+2) (UInt64.ofNat ((loc.page%2^64).toNat))
  (b.writeU8 (m+10) (UInt8.ofNat loc.offset)).writeU64 (m+11) 1

variable {s t : SvmState} {m width : Ptr} {x : Venue.Tick.Member}

theorem select (h : Linked s m width x) (out : TickCompute.Result s t width x)
    (side : UInt8) (sideEq : side = (Venue.Tick.atTick x width.toNat).side) :
    let loc := Venue.Tick.atTick x width.toNat
    (valid loc → finish m (base s) side t = .ok () (put t m loc)) ∧
    (¬ valid loc → finish m (base s) side t = .err 6021 t) := by
  let lo := t.readU64 (base s+32)
  let hi := t.readU64 (base s+40)
  have eq : WideValue.join lo hi = WideDivide.pack (index x width) := by
    have val := out.floor
    rw [value,UInt64.add_assoc] at val
    exact val
  have pg := TickPage.signed eq
  have check := TickPage.range eq (bounded h)
  have pge := congrArg UInt64.ofNat pg.1
  have off := congrArg UInt8.ofNat pg.2
  rw [UInt64.ofNat_toNat] at pge
  rw [UInt8.ofNat_toNat] at off
  rw [sideEq,location]
  dsimp only [valid]
  constructor
  · intro ok
    have go : SolanaM.require (fits hi) 6021 t = .ok () t := by rw [check.mpr ok];rfl
    rw [finish,CollectSequence.bind (show loadU64 (base s) 32 t = .ok lo t by rfl),
      CollectSequence.bind (show loadU64 (base s) 40 t = .ok hi t by rfl),
      CollectSequence.bind go,pge,off]
    simp only [write,Bind.bind,SolanaM.bind,storeU8,rawStoreU8,storeU64,rawStoreU64,
      UInt64.add_zero,put]
  · intro bad
    have stop : SolanaM.require (fits hi) 6021 t = .err 6021 t := by
      rw [Bool.eq_false_iff.mpr (mt check.mp bad)];rfl
    rw [finish,CollectSequence.bind (show loadU64 (base s) 32 t = .ok lo t by rfl),
      CollectSequence.bind (show loadU64 (base s) 40 t = .ok hi t by rfl),CollectSequence.refused stop]

theorem computeWith (m width : Ptr) (k : Ptr × Ptr → SolanaM Unit) :
    (TickCompute.compute m width >>= k) = (do
      SolanaM.require (width > 0 && width ≤ 1000000000000000) 6021
      let q ← loadU64 m 27
      SolanaM.require (amount q > 0 && amount q ≤ 100000000) 6021
      let b ← stackAlloc 48
      Wide.product b (amount q) width
      Wide.times b b 1000000
      Wide.abs (b+16) (m+43)
      Tick.quotient (b+32) (b+16) b (decide (short q) != (← Wide.sign (m+43)))
      k (b,q) : SolanaM Unit) := by
  simp only [TickCompute.compute,init,GovernRole.assoc,CreateInvoke.pureBind]

theorem parts (m width : Ptr) :
    Tick.locate m width = (do
      let pair ← TickCompute.compute m width
      finish m pair.1 (if short pair.2 then 1 else 0) : SolanaM Unit) := by
  rewrite [computeWith]
  rfl

theorem decision (room : Space s m) (h : Linked s m width x) :
    let loc := Venue.Tick.atTick x width.toNat
    ∃ t, TickCompute.Result s t width x ∧
      (valid loc → Tick.locate m width s = .ok () (put t m loc)) ∧
      (¬ valid loc → Tick.locate m width s = .err 6021 t) := by
  obtain ⟨v,op,out⟩ := TickCompute.run room h
  refine ⟨v,out,?_⟩
  rw [parts,CollectSequence.bind op]
  apply select h out
  simp only [location,(decode _).1,h.quantity]

theorem accepted (room : Space s m) (h : Linked s m width x) :
    (∃ t, Tick.locate m width s = .ok () t) ↔ valid (Venue.Tick.atTick x width.toNat) := by
  obtain ⟨v,_,pass,stop⟩ := decision room h
  constructor
  · rintro ⟨t,ok⟩
    by_cases fits : valid (Venue.Tick.atTick x width.toNat)
    · exact fits
    rw [stop fits] at ok
    contradiction
  · intro fits
    exact ⟨_,pass fits⟩

end Program.TickLocate
