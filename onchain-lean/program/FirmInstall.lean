import FirmChange

namespace Program.FirmInstall
open LeanSVM Owner

/-! One complete pass over each length-delimited side at structural publication.
The caller supplies the instruction body after the selector and expected sequence. -/
@[noinline] def segment (base count index previous family : Ptr) : SolanaM Ptr := do
  if count <= index then
    return previous
  else
    let p := base+12*index
    let first ← if index == 0 then pure 0 else loadU32 (p-12) 0
    let stop := (← loadU32 p 0).toUInt64
    let offset := (← loadU32 p 4).toUInt64
    let slope := (← loadU32 p 8).toUInt64
    SolanaM.require (first.toUInt64 < stop && stop <= 100000000 && previous <= offset &&
      (family != 1 || slope == 0)) 6014
    return offset + slope * (stop-first.toUInt64-1)

@[noinline] def block (base count start previous family : Ptr) : SolanaM Ptr := do
  let v1 ← segment base count (start+0) previous family
  let v2 ← segment base count (start+1) v1 family
  let v3 ← segment base count (start+2) v2 family
  let v4 ← segment base count (start+3) v3 family
  let v5 ← segment base count (start+4) v4 family
  let v6 ← segment base count (start+5) v5 family
  let v7 ← segment base count (start+6) v6 family
  segment base count (start+7) v7 family

@[noinline] def scan (base count start previous family : Ptr) : SolanaM Ptr := do
  let v1 ← block base count (start+0) previous family
  let v2 ← block base count (start+8) v1 family
  let v3 ← block base count (start+16) v2 family
  let v4 ← block base count (start+24) v3 family
  let v5 ← block base count (start+32) v4 family
  let v6 ← block base count (start+40) v5 family
  let v7 ← block base count (start+48) v6 family
  block base count (start+56) v7 family

@[noinline] def erase (p n i : Ptr) : SolanaM Unit := do
  if i < n then
    storeU64 (p+12*i) 0 0
    storeU32 (p+12*i) 8 0

@[noinline] def eraseEight (p n start : Ptr) : SolanaM Unit := do
  erase p n (start+0)
  erase p n (start+1)
  erase p n (start+2)
  erase p n (start+3)
  erase p n (start+4)
  erase p n (start+5)
  erase p n (start+6)
  erase p n (start+7)

@[noinline] def eraseSide (p n start : Ptr) : SolanaM Unit := do
  eraseEight p n (start+0)
  eraseEight p n (start+8)
  eraseEight p n (start+16)
  eraseEight p n (start+24)
  eraseEight p n (start+32)
  eraseEight p n (start+40)
  eraseEight p n (start+48)
  eraseEight p n (start+56)

@[noinline] def clear (p n : Ptr) : SolanaM Unit := do
  eraseSide p n 0
  eraseSide p n 64

/-- Anchor clears the vacated part of a shorter serialized value.
The unused space past the old value remains untouched. -/
@[noinline] def terms (b x size : Ptr) : SolanaM Unit := do
  let bids := (← loadU32 b 206).toUInt64
  check (bids <= 128)
  let asks := (← loadU32 (b + 12*bids) 210).toUInt64
  check (bids+asks <= 128)
  let prior := 27+12*(bids+asks)
  memcpy (b+187) (x+56) size
  if size < prior then
    clear (b+187+size) ((prior-size)/12)

@[noinline] def commit (b x size clk low high : Ptr) : SolanaM Unit := do
  let gen ← loadU64 b 106
  let seq ← loadU64 b 114
  SolanaM.require (gen != 0xffffffffffffffff && seq != 0xffffffffffffffff) 6010
  memcpy (b+74) x 32
  storeU64 b 106 (gen+1)
  storeU64 b 114 (seq+1)
  storeU64 b 130 (← loadU64 x 32)
  storeU64 b 138 low
  storeU64 b 146 high
  storeU64 b 154 (← loadU64 clk 0)
  storeU64 b 162 (← loadU64 clk 32)
  memcpy (b+170) (x+40) 16
  storeU8 b 186 1
  terms b x size

@[noinline] def finish (b x total expected low high : Ptr) : SolanaM Unit := do
  let clk ← stackAlloc 40
  check ((← getClock clk) == 0)
  let anchor ← loadU64 x 32
  SolanaM.require ((← loadU64 b 114) == expected && low <= anchor && anchor <= high &&
    (← loadU64 clk 0) < (← loadU64 x 40) &&
    ((← loadU64 clk 32) ^^^ 0x8000000000000000) < ((← loadU64 x 48) ^^^ 0x8000000000000000)) 6014
  commit b x (total-56) clk low high

@[noinline] def lengths (x len : Ptr) : SolanaM Ptr := do
  SolanaM.require (len >= 83) Err.invalidInstructionData
  let bids := (← loadU32 x 75).toUInt64
  let ask := 79 + 12*bids
  SolanaM.require (len >= ask+4) Err.invalidInstructionData
  let asks := (← loadU32 (x+ask) 0).toUInt64
  let total := 83+12*(bids+asks)
  SolanaM.require (len >= total) Err.invalidInstructionData
  SolanaM.require ((bids != 0 || asks != 0) && bids <= 64 && asks <= 64) 6014
  return total

@[noinline] def kind (x : Ptr) : SolanaM Ptr := do
  let family := (← loadU8 x 56).toUInt64
  let ttl ← loadU16 x 57
  SolanaM.require ((family == 1 || family == 2) && ttl > 0 && ttl <= 800 &&
    (← loadU64 x 59) <= 100000000 && (← loadU64 x 67) <= 100000000) 6014
  return family

@[noinline] def replace (b x len expected depth : Ptr) : SolanaM Unit := do
  let total ← lengths x len
  let family ← kind x
  let bids := (← loadU32 x 75).toUInt64
  let ask := 79 + 12*bids
  let asks := (← loadU32 (x+ask) 0).toUInt64
  let bid ← scan (x+79) bids 0 0 family
  let offer ← scan (x+ask+4) asks 0 0 family
  let low := bid+1
  SolanaM.require (low+offer <= 1000000000) 6014
  let high := 1000000000-offer
  finish b x total expected low high
  storeU64 b 122 depth

end Program.FirmInstall
