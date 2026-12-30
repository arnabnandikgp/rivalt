import Cash

/-! Signed isolated release. A member image is the 27-byte indexed location
followed by signed lots, weighted key and funded ticks, all 16 bytes each.
The extra word after the image holds the whole-atom charge to active custody. -/
namespace Program.Tick
open LeanSVM Owner

-- Long division by a positive tick scale. Each step consumes one bit of
-- the magnitude. Negative inexact quotients round down before page splitting.
@[noinline] def quotient (out x d : Ptr) (negative : Bool) : SolanaM Unit := do
  let buf ← stackAlloc 32
  let one := buf+16
  Wide.set one 1 0
  Wide.set out 0 0
  Wide.set buf 0 0
  check (!(← Wide.zero d) && (← loadU64 d 8) < 0x4000000000000000)
  Wide.octet out buf one d (← loadU8 x 15).toUInt64
  Wide.octet out buf one d (← loadU8 x 14).toUInt64
  Wide.octet out buf one d (← loadU8 x 13).toUInt64
  Wide.octet out buf one d (← loadU8 x 12).toUInt64
  Wide.octet out buf one d (← loadU8 x 11).toUInt64
  Wide.octet out buf one d (← loadU8 x 10).toUInt64
  Wide.octet out buf one d (← loadU8 x 9).toUInt64
  Wide.octet out buf one d (← loadU8 x 8).toUInt64
  Wide.octet out buf one d (← loadU8 x 7).toUInt64
  Wide.octet out buf one d (← loadU8 x 6).toUInt64
  Wide.octet out buf one d (← loadU8 x 5).toUInt64
  Wide.octet out buf one d (← loadU8 x 4).toUInt64
  Wide.octet out buf one d (← loadU8 x 3).toUInt64
  Wide.octet out buf one d (← loadU8 x 2).toUInt64
  Wide.octet out buf one d (← loadU8 x 1).toUInt64
  Wide.octet out buf one d (← loadU8 x 0).toUInt64
  if negative then
    if !(← Wide.zero buf) then Wide.add out out one
    Wide.negate out out

@[noinline] def locate (member width : Ptr) : SolanaM Unit := do
  SolanaM.require (width > 0 && width <= 1000000000000000) 6021
  let q ← loadU64 member 27
  let short := q >= 0x8000000000000000
  let size := if short then 0-q else q
  SolanaM.require (size > 0 && size <= 100000000) 6021
  let buf ← stackAlloc 48
  Wide.product buf size width
  Wide.times buf buf 1000000
  Wide.abs (buf+16) (member+43)
  quotient (buf+32) (buf+16) buf (short != (← Wide.sign (member+43)))
  let lo ← loadU64 buf 32
  let hi ← loadU64 buf 40
  SolanaM.require (hi < 32 || hi >= 0xffffffffffffffe0) 6021
  storeU8 member 0 1
  storeU8 member 1 (if short then 1 else 0)
  storeU64 member 2 ((lo >>> 6) ||| (hi <<< 58))
  storeU8 member 10 (lo &&& 63).toUInt8
  storeU64 member 11 1

@[noinline] def memberImage (dst p claims cash width : Ptr) : SolanaM Unit := do
  let q ← loadU64 p 57
  let fraction ← loadU64 p 149
  SolanaM.require (fraction < 1000000000000 && (cash < 1000000000000000 ||
    (cash == 1000000000000000 && fraction == 0))) 6009
  Wide.set dst 0 0
  Wide.set (dst+11) 0 0
  storeU64 dst 75 cash
  if (← loadU32 p 145) != 0 then
    storeU8 dst 0 2
    return ()
  if q == 0 then return ()
  Wide.set (dst+27) q (if q >= 0x8000000000000000 then 0xffffffffffffffff else 0)
  let rem ← stackAlloc 16
  Wide.set rem fraction 0
  Wide.product (dst+59) cash 1000000000000
  Wide.add (dst+59) (dst+59) rem
  Wide.sub (dst+43) (p+65) (dst+59)
  Wide.sub (dst+43) (dst+43) claims
  Wide.sub (dst+43) (dst+43) (claims+16)
  Wide.sub (dst+43) (dst+43) (claims+32)
  locate dst width

@[noinline] def page (ctx rec member : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  storeU32 buf 80 0x6b636974
  seed buf 0 (buf+80) 4
  seed buf 16 (rec+75) 4
  seed buf 32 (member+1) 1
  seed buf 48 (rec+79) 2
  seed buf 64 (member+2) 8
  let pid ← loadU64 ctx 0
  check ((← tryFindProgramAddress buf 5 pid (buf+88) (buf+120)) == 0)
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← Collect.seek start (buf+88) n
  SolanaM.require (left > 0 && left <= n) 6022
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← inputAddr (← Input.skipAccounts start i) 4481
  requireWritable acc 6028
  Govern.record acc pid 4393 0x8340c5cf9cc3b1ee 6021
  let a := AccountView.dataPtr acc
  SolanaM.require ((← loadU8 a 9) == (← loadU8 buf 120) &&
    (← loadU32 a 10) == (← loadU32 rec 75) &&
    (← loadU8 a 14) == (← loadU8 member 1) &&
    (← loadU16 a 15) == (← loadU16 rec 79) &&
    (← loadU64 a 17) == (← loadU64 member 2) && (← loadU64 a 25) == 1) 6021
  return a

@[noinline] def backed (cell whole : Ptr) : SolanaM Unit := do
  let b ← stackAlloc 48
  Wide.set b 0x9fd0803ce8000000 0x33b2e3c
  Wide.product (b+16) whole 1000000000000
  SolanaM.require (whole <= 1000000000000000 && !(← Wide.less b (cell+44)) &&
    !(← Wide.less (cell+44) (b+16))) 6013
  Wide.sub (b+16) (cell+44) (b+16)
  Wide.product (b+32) (← loadU32 cell 0).toUInt64 999999999999
  SolanaM.require (!(← Wide.less (b+32) (b+16))) 6013

-- Divide the signed aggregate envelope by 10000 before multiplying.
@[noinline] def envelope (cell : Ptr) : SolanaM UInt64 := do
  let b ← stackAlloc 64
  Wide.abs b (cell+12)
  let size ← loadU64 b 0
  SolanaM.require ((← loadU64 b 8) == 0 && size <= 5671372782015) 6024
  Wide.set (b+16) 0xa15d09519be00000 0xa2
  Wide.times (b+16) (b+16) size
  Wide.set (b+32) 0x94af4f0d844d013a 0x346dc5d638865
  Wide.sub (b+32) (b+32) (b+16)
  Wide.abs (b+48) (cell+28)
  SolanaM.require (!(← Wide.less (b+32) (b+48))) 6024
  return size

@[noinline] def consistent (cell member : Ptr) : SolanaM Unit := do
  if (← loadU32 cell 0) == 0 then
    SolanaM.require ((← Wide.zero (cell+12)) && (← Wide.zero (cell+28)) &&
      (← Wide.zero (cell+44))) 6023
  else
    SolanaM.require ((← loadU64 cell 4) > 0 && !(← Wide.zero (cell+12)) &&
      (← Wide.sign (cell+12)) == (← Wide.sign (member+27))) 6023

@[noinline] def cellAt (a member : Ptr) : SolanaM Ptr := do
  let offset := (← loadU8 member 10).toUInt64
  SolanaM.require (offset < 64) 6021
  let cell := a+41+60*offset
  let bit := (← loadU64 a 33) &&& (1 <<< offset)
  SolanaM.require ((bit == 0) == ((← loadU32 cell 0) == 0)) 6021
  consistent cell member
  backed cell (← loadU64 a (3881+8*offset))
  let _ ← envelope cell
  return cell

@[noinline] def depart (a member : Ptr) : SolanaM Unit := do
  let cell ← cellAt a member
  let count ← loadU32 cell 0
  SolanaM.require (count > 0 && (← loadU64 cell 4) == (← loadU64 member 19) &&
    !(← Wide.less (cell+44) (member+59))) 6023
  let off := (← loadU8 member 10).toUInt64
  SolanaM.require (off < 64) 6021
  let atWhole := a+3881+8*off
  let before ← loadU64 atWhole 0
  let cash ← loadU64 member 75
  SolanaM.require (cash <= before) 6013
  storeU32 cell 0 (count-1)
  storeU64 atWhole 0 (before-cash)
  if count == 1 then storeU64 a 33 ((← loadU64 a 33) &&& ((0xffffffffffffffff : UInt64) - (1 <<< off)))
  Wide.sub (cell+12) (cell+12) (member+27)
  Wide.sub (cell+28) (cell+28) (member+43)
  Wide.sub (cell+44) (cell+44) (member+59)
  consistent cell member
  backed cell (before-cash)
  let _ ← envelope cell
  return ()

@[noinline] def arrive (a member cap : Ptr) (stay : Bool) : SolanaM Unit := do
  let cell ← cellAt a member
  let count ← loadU32 cell 0
  SolanaM.require (count < 0xffffffff) 6011
  if count == 0 && !stay then Owner.bump cell 4
  storeU64 member 19 (← loadU64 cell 4)
  let off := (← loadU8 member 10).toUInt64
  SolanaM.require (off < 64) 6021
  let atWhole := a+3881+8*off
  let whole := (← loadU64 atWhole 0) + (← loadU64 member 75)
  storeU32 cell 0 (count+1)
  storeU64 atWhole 0 whole
  storeU64 a 33 ((← loadU64 a 33) ||| (1 <<< off))
  Wide.add (cell+12) (cell+12) (member+27)
  Wide.add (cell+28) (cell+28) (member+43)
  Wide.add (cell+44) (cell+44) (member+59)
  consistent cell member
  backed cell whole
  SolanaM.require ((← envelope cell) <= cap) 6024

@[noinline] def before (ctx r p layout : Ptr) : SolanaM Unit := do
  let old := ctx+240
  memberImage old p (p+81) (← loadU64 p 45) (← loadU64 layout 46)
  let indexed ← loadU8 old 0
  SolanaM.require (indexed == (← loadU8 r 81)) 6023
  if indexed == 2 then
    SolanaM.require (← Wide.zero (r+92)) 6023
  if indexed != 1 then return ()
  SolanaM.require ((← loadU8 r 82) == (← loadU8 old 1) &&
    (← loadU64 r 83) == (← loadU64 old 2) && (← loadU8 r 91) == (← loadU8 old 10) &&
    (← loadU64 r 92) == 1 && (← loadU64 r 100) > 0) 6023
  storeU64 old 19 (← loadU64 r 100)
  let a ← page ctx r old
  let cell ← cellAt a old
  SolanaM.require ((← loadU64 cell 4) == (← loadU64 old 19) &&
    (← loadU32 cell 0) > 0) 6023
  storeU64 ctx 416 a

@[noinline] def after (ctx r p layout cash : Ptr) : SolanaM Unit := do
  let dest := ctx+328
  SolanaM.require ((← loadU64 p 137) == 0 || (← loadU32 p 145) != 0) 6012
  memberImage dest p (ctx+160) cash (← loadU64 layout 46)
  if (← loadU8 dest 0) == 1 then
    storeU64 ctx 424 (← page ctx r dest)
  SolanaM.require ((← loadU64 r 108) != 0xffffffffffffffff) 6010

@[noinline] def migrate (ctx layout r : Ptr) : SolanaM Unit := do
  let old := ctx+240
  let dest := ctx+328
  if (← loadU8 dest 0) == 1 then
    let a ← inputAddr (← loadU64 ctx 416) 4393
    let b ← inputAddr (← loadU64 ctx 424) 4393
    let stay := a == b && (← loadU8 old 10) == (← loadU8 dest 10)
    depart a old
    arrive b dest (← loadU64 layout 56) stay
  memcpy (r+81) dest 27

end Program.Tick
