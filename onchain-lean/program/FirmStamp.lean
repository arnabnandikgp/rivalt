import FirmBuild

namespace Program.FirmStamp
open Venue Wire
open LeanSVM LeanSVM.Verify CashAccounts CashWire OwnerImage FundChunk
open FirmRule
open MakerInitRule (part)
variable {s t u : SvmState} {b p q clk : Ptr} {i n : Nat} {book : Raw} {x y : Bytes}
    {e : FirmRule.Env} {depth : Ptr} {lo hi : Nat}

open FirmBuild

def stamp (b p clk low high : Ptr) : SolanaM Unit := do
  storeU64 b 130 (← loadU64 p 32)
  storeU64 b 138 low
  storeU64 b 146 high
  storeU64 b 154 (← loadU64 clk 0)
  storeU64 b 162 (← loadU64 clk 32)
  memcpy (b+170) (p+40) 16
  storeU8 b 186 1

theorem read {v : Ptr} (c : Chunk s t b i y) (clock : s.readU64 clk = v) (low : clk.toNat+8 ≤ b.toNat) :
    t.readU64 clk = v := by
  rw [← clock]
  apply MemBytes.readU64_of_mem_eq (by have := b.toNat_lt;omega)
  intro j a z
  apply c.frame
  unfold inSpanNat
  omega

theorem run (c : Chunk s t b 130 (head book x)) (data : BytesAt s p x) (wide : 56 ≤ x.length)
    (apart : b.toNat+1750 ≤ p.toNat) (below : clk.toNat+40 ≤ b.toNat)
    (slot : s.readU64 clk = e.slot) (time : s.readU64 (clk+32) = e.time)
    (lower : lo < 2^64) (upper : hi < 2^64) :
    ∃ u, stamp b p clk (UInt64.ofNat lo) (UInt64.ofNat hi) t = .ok () u ∧
      Chunk s u b 187 (prefixBytes e book x lo hi) := by
  have cap : b.toNat+1750 ≤ 2^64 := by have := p.toNat_lt;omega
  have timePos : (clk+32).toNat = clk.toNat+32 := u64_add_ofNat_toNat_noWrap (k := 32) (by omega)
  have img := c.keep data (.inl (by omega))
  have a := push c cap (by decide) (t.readU64 (p+32))
  have l := push a cap (by decide) (UInt64.ofNat lo)
  have r := push l cap (by decide) (UInt64.ofNat hi)
  have sl := read r slot (by omega)
  have d := push r cap (by decide) e.slot
  have tm := read d time (by omega)
  have et := push d cap (by decide) e.time
  obtain ⟨u,op,copy⟩ := MakerInitSpan.field et data 40 16 (by omega) (by omega)
  have full := copy.join (FundChunk.byte u (b+186) 1) rfl (by omega)
  have raw : encode 8 (t.readU64 (p+32)).toNat = part x 32 8 := by
    have eq := read64 img 32 (by omega)
    change (t.readU64 (p+32)).toNat = _ at eq
    rw [eq,Wire.read]
    have r := (Output.recover (part x 32 8)).2
    rw [show (part x 32 8).length = 8 by simp [MakerInitRule.part];omega] at r
    exact r
  rw [raw,UInt64.toNat_ofNat',UInt64.toNat_ofNat',Nat.mod_eq_of_lt lower,Nat.mod_eq_of_lt upper] at full
  refine ⟨_,?_,full⟩
  rw [stamp]
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,storeU64,rawStoreU64,UInt64.add_zero]
  let priced := ((t.writeU64 (b+130) (t.readU64 (p+32))).writeU64 (b+138)
    (UInt64.ofNat lo)).writeU64 (b+146) (UInt64.ofNat hi)
  change priced.readU64 clk = e.slot at sl
  change (priced.writeU64 (b+154) e.slot).readU64 (clk+32) = e.time at tm
  change memcpy (b+170) (p+40) 16
    ((priced.writeU64 (b+154) e.slot).writeU64 (b+162) e.time) = .ok () u at op
  simp only [priced] at sl tm op
  rw [sl,tm,op]
  rfl

end Program.FirmStamp
