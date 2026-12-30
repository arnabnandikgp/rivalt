import TickVisit
import TickProof

namespace Program.TickCell
open LeanSVM LeanSVM.Verify Venue OwnerImage CashWire WideMemory FundSigned

/-! Decode a 60-byte aggregate and its separate whole-atom balance. -/
def cell (s : SvmState) (p whole : Ptr) : Venue.Tick.Cell :=
  ⟨⟨signed (value s (p+12)),signed (value s (p+28)),value s (p+44)⟩,
    (s.readU32 p).toNat,(s.readU64 (p+4)).toNat,whole.toNat⟩

def entry (a : Raw) (i : Nat) : Venue.Tick.Cell :=
  let off := 41+60*i
  ⟨⟨RiskWire.signed a.data (off+12) 16,RiskWire.signed a.data (off+28) 16,
    Wire.read a.data (off+44) 16⟩,Wire.read a.data off 4,Wire.read a.data (off+4) 8,
    Wire.read a.data (3881+8*i) 8⟩

def occupied (a : Raw) (i : Nat) :=
  (Wire.read a.data 33 8).testBit i = decide (0 < (entry a i).count)

def ptr (p : Ptr) (i : Nat) := p+41+60*UInt64.ofNat i
def wholeAt (p : Ptr) (i : Nat) := p+(3881+8*UInt64.ofNat i)

structure Room (s : SvmState) (p : Ptr) (n : Nat) : Prop where
  stack : n ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ p.toNat
  fits : p.toNat+60 ≤ 2^64

variable {s : SvmState} {p : Ptr} {a l : Raw} {i shard : Nat}
    {loc : Venue.Tick.Location} {e : Governance.Env}

theorem host (page : -(2^63) ≤ loc.page ∧ loc.page < 2^63) (off : loc.offset < 64)
    (c : Venue.Tick.Cell) :
    Venue.Tick.page e l shard loc a = some c ↔ TickHeader.accepts e a l shard loc ∧
      occupied a loc.offset ∧ c = entry a loc.offset := by
  have low : -9223372036854775808 ≤ loc.page := page.1
  have high : loc.page < 9223372036854775808 := page.2
  simp [Venue.Tick.page,Option.bind_eq_some_iff,OwnerContract.guarded,TickHeader.accepts,
    TickHeader.seeds,occupied,entry,low,high,off,and_assoc,eq_comm (a := c)]
  intros
  rfl

theorem offset (p : Ptr) (i n : Nat) :
    ptr p i + UInt64.ofNat n = p + UInt64.ofNat (41+60*i+n) := by
  simp only [ptr,UInt64.ofNat_add,UInt64.ofNat_mul,UInt64.add_assoc]
  rfl

theorem decoded (im : BytesAt s p a.data) (sz : a.data.length = 4393) (off : i < 64) :
    cell s (ptr p i) (s.readU64 (wholeAt p i)) = entry a i := by
  have cast : ptr p i = p+UInt64.ofNat (41+60*i) := by
    rw [UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc];rfl
  have atWhole : wholeAt p i = p+UInt64.ofNat (3881+8*i) := by
    rw [UInt64.ofNat_add,UInt64.ofNat_mul];rfl
  have qty : signed (value s (ptr p i+12)) = RiskWire.signed a.data (41+60*i+12) 16 := by
    rw [← decode im _ (by omega),← offset];rfl
  have wt : signed (value s (ptr p i+28)) = RiskWire.signed a.data (41+60*i+28) 16 := by
    rw [← decode im _ (by omega),← offset];rfl
  have cash : value s (ptr p i+44) = Wire.read a.data (41+60*i+44) 16 := by
    rw [← WideMemory.read im _ (by omega),← offset];rfl
  have gen : (s.readU64 (ptr p i+4)).toNat = Wire.read a.data (41+60*i+4) 8 := by
    rw [← read64 im _ (by omega),← offset];rfl
  rw [cell,qty,wt,cash,gen,atWhole,cast,read32 im _ (by omega),read64 im _ (by omega)]
  rfl

theorem room (im : BytesAt s p a.data) (sz : a.data.length = 4393) (off : i < 64) :
    (ptr p i).toNat = p.toNat+41+60*i ∧ (ptr p i).toNat+60 ≤ p.toNat+3881 ∧
      (wholeAt p i).toNat = p.toNat+3881+8*i ∧ (wholeAt p i).toNat+8 ≤ p.toNat+4393 := by
  have cap := im.fits
  have pos : (ptr p i).toNat = p.toNat+(41+60*i) := by
    rw [show ptr p i = p+UInt64.ofNat (41+60*i) by
      rw [UInt64.ofNat_add,UInt64.ofNat_mul,← UInt64.add_assoc];rfl]
    exact u64_add_ofNat_toNat_noWrap (by omega)
  have wh : (wholeAt p i).toNat = p.toNat+(3881+8*i) := by
    rw [show wholeAt p i = p+UInt64.ofNat (3881+8*i) by
      rw [UInt64.ofNat_add,UInt64.ofNat_mul];rfl]
    exact u64_add_ofNat_toNat_noWrap (by omega)
  omega

end Program.TickCell
