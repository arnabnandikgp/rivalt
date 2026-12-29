import Wide

/-! Local schema-7 debt collection. The first pass checks all snapshots and computes
the complete portfolio. Only the second pass visits settlement shards and emits
receipts, including the attempted prefix of a later refused withdrawal. -/
namespace Program.Collect
open LeanSVM Owner

-- Context contains pid, domain account, owner key, remaining count, used mask,
-- the 40-byte clock, debt, initial requirement, loss, paid prefix, charged atoms,
-- and the first remaining-account cursor at 152. Row scratch begins at 160.
-- Extra accounts may arrive in any order. Each successful lookup marks the
-- original instruction index. No writable destination is taken from scratch.
def seek (cursor key n : Ptr) : SolanaM Ptr := do
  if h : n = 0 then
    return 0
  else
    let p ← inputAddr cursor 88
    -- An eight-byte alias of a prefix account has no key of its own.
    -- Advance past it without setting a bit in the witness mask.
    if (← rawLoadU8 p) == ABI.nonDupMarker then
      if ← pubkeyEq (AccountView.keyPtr p) key then return n
    let next ← AccountView.nextPassed p
    seek next key (n-1)
termination_by n.toNat
decreasing_by
  have hz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have ho : (1 : UInt64).toNat = 1 := rfl
  change (n - 1).toNat < n.toNat
  rw [UInt64.toNat_sub_of_le, ho]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [ho]; omega)

@[inline] def lookup (ctx seeds count : Ptr) : SolanaM Ptr := do
  let key ← stackAlloc 40
  check ((← tryFindProgramAddress seeds count (← loadU64 ctx 0) key (key+32)) == 0)
  let n ← loadU64 ctx 24
  let start ← loadU64 ctx 152
  let left ← seek start key n
  SolanaM.require (left > 0 && left <= n) 6027
  let i := n-left
  storeU64 ctx 32 ((← loadU64 ctx 32) ||| (1 <<< i))
  let acc ← Input.skipAccounts start i
  inputAddr acc 331

@[noinline] def finish (ctx : Ptr) : SolanaM Unit := do
  let n ← loadU64 ctx 24
  let mask : UInt64 := if n == 64 then 0xffffffffffffffff else (1 <<< n) - 1
  SolanaM.require ((← loadU64 ctx 32) == mask) 6028

@[noinline] def snapshot (ctx slot : Ptr) : SolanaM Ptr := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 112
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 slot 4
  check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  let state ← lookup ctx buf 2
  Govern.record state pid 51 0xc2a4605fd77b7d00
  let s := AccountView.dataPtr state
  requireKeyEq (s+10) (buf+64) 6027
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  seed buf 0 (buf+48) 9
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 slot 4
  let risk ← lookup ctx buf 3
  Govern.record risk pid 243 0x0daa795200b17e82
  let a : UInt64 := AccountView.dataPtr risk
  requireKeyEq (a+11) (AccountView.keyPtr d) 6027
  requireKeyEq (a+43) (buf+64) 6027
  SolanaM.require ((← loadU32 a 75) == (← loadU32 slot 0)) 6027
  let profile ← loadU8 a 10
  SolanaM.require ((profile == 1 || profile == 2) && (← loadU64 a 230) > 0 &&
    (← loadU64 a 169) == (← loadU64 s 42)) 6018
  let pubSlot ← loadU64 a 119
  let pubTime ← loadU64 a 127
  let height ← loadU64 ctx 40
  let now ← loadU64 ctx 72
  SolanaM.require (pubSlot <= height && height - pubSlot <= 4000 && pubTime <= now &&
    now < 0x8000000000000000 && now - pubTime <= 600) 6018
  let next ← loadU64 a 205
  SolanaM.require (now < next && next < 0x8000000000000000) 6019
  let status ← loadU8 a 213
  SolanaM.require (status <= 2 && (← loadU64 a 214) > 0 &&
    (status == 0 || (← loadU64 a 222) > 0)) 6020
  let initial ← loadU16 a 177
  let maint ← loadU16 a 179
  let price ← loadU64 a 135
  SolanaM.require (initial <= 10000 && maint < 10000 && maint <= initial &&
    price > 0 && price <= 1000000000000000 && (← loadU64 a 143) == 0 &&
    Activate.inRange (← loadU64 a 181) (← loadU64 a 189) 0x35c9adc5dea00000 0x36) 6007
  return a

-- Divisibility for basis and checkpoint. The divisor is at most 10^8.
@[noinline] def multiple (p d : Ptr) : SolanaM Bool := do
  let hi ← loadU64 p 8
  let lo ← loadU64 p 0
  let r : UInt64 := ((hi % d) * (4294967296 : UInt64) + (lo >>> (32 : UInt64))) % d
  return (r * (4294967296 : UInt64) + (lo &&& 0xffffffff)) % d == 0

-- Four digits in base 65536. d is 10^10 or 10^12. Each intermediate
-- numerator is below 65536*d. A charge above u64 cannot be funded.
@[noinline] def ceiling (p d : Ptr) : SolanaM UInt64 := do
  let hi ← loadU64 p 8
  let lo ← loadU64 p 0
  SolanaM.require (hi < d) 6012
  let a : UInt64 := hi * (65536 : UInt64) + (lo >>> (48 : UInt64))
  let b : UInt64 := (a % d) * (65536 : UInt64) + ((lo >>> (32 : UInt64)) &&& 65535)
  let c : UInt64 := (b % d) * (65536 : UInt64) + ((lo >>> (16 : UInt64)) &&& 65535)
  let e : UInt64 := (c % d) * (65536 : UInt64) + (lo &&& 65535)
  let q : UInt64 := (((a/d)*65536 + b/d)*65536 + c/d)*65536 + e/d
  if e % d == 0 then return q
  SolanaM.require (q != 0xffffffffffffffff) 6012
  return q+1

@[inline] def coefficient (p : Ptr) : SolanaM Unit := do
  SolanaM.require (Activate.inRange (← loadU64 p 0) (← loadU64 p 8)
    0x85acef8100000000 0x4ee2d6d415b) 6012

@[noinline] def position (slot size : Ptr) (short : Bool) : SolanaM Unit := do
  SolanaM.require (size <= 100000000) 6012
  coefficient (slot+44)
  coefficient (slot+60)
  if size == 0 then
    SolanaM.require ((← Wide.zero (slot+12)) && (← Wide.zero (slot+28))) 6012
  else
    let buf ← stackAlloc 48
    Wide.scale buf
    Wide.times buf buf size
    Wide.abs (buf+16) (slot+12)
    Wide.abs (buf+32) (slot+28)
    SolanaM.require ((← Wide.sign (slot+12)) == short &&
      ((← loadU64 buf 24) > 0 || (← loadU64 buf 16) >= size * 1000000) &&
      !(← Wide.less buf (buf+16)) && !(← Wide.less buf (buf+32)) &&
      (← multiple (buf+16) 1000000) && (← multiple (buf+32) size)) 6012

-- Result row holds the new checkpoint, surviving trading and funding credit
-- and exact debit. A gain from marking an open leg is never distributed.
@[noinline] def settle (slot a row size : Ptr) (short : Bool) : SolanaM Unit := do
  Wide.times row (a+181) size
  if short then Wide.negate row row
  let net ← stackAlloc 32
  Wide.add (net+16) (slot+60) (slot+28)
  Wide.sub (net+16) (net+16) row
  coefficient (net+16)
  Wide.add net (slot+44) (net+16)
  if ← Wide.sign net then
    Wide.set (row+16) 0 0
    Wide.set (row+32) 0 0
    Wide.negate (row+48) net
  else
    Wide.set (row+48) 0 0
    if ← Wide.sign (slot+44) then
      Wide.set (row+16) 0 0
      Wide.copy (row+32) net
    else if ← Wide.sign (net+16) then
      Wide.copy (row+16) net
      Wide.set (row+32) 0 0
    else
      Wide.copy (row+16) (slot+44)
      Wide.copy (row+32) (net+16)

@[noinline] def prepare (ctx slot row : Ptr) : SolanaM Unit := do
  let a ← snapshot ctx slot
  let q ← loadU64 slot 4
  let short := q >= 0x8000000000000000
  let size := if short then 0-q else q
  position slot size short
  settle slot a row size short
  Wide.add (ctx+80) (ctx+80) (row+48)
  let mark ← stackAlloc 32
  Wide.product mark size (← loadU64 a 135)
  Wide.times (mark+16) mark (← loadU16 a 177).toUInt64
  Wide.add (ctx+96) (ctx+96) (mark+16)
  Wide.times mark mark 1000000
  if short then Wide.negate mark mark
  Wide.sub mark mark (slot+12)
  Wide.add mark mark (row+16)
  Wide.add mark mark (row+32)
  if ← Wide.sign mark then Wide.sub (ctx+112) (ctx+112) mark

@[noinline] def admit (ctx cash held amount : Ptr) : SolanaM UInt64 := do
  SolanaM.require (cash <= 1000000000000000 && held <= cash && amount > 0 &&
    amount <= cash-held) 6012
  let debt ← ceiling (ctx+80) 1000000000000
  let initial ← ceiling (ctx+96) 10000000000
  let loss ← ceiling (ctx+112) 1000000000000
  let free := cash-held-amount
  SolanaM.require (debt <= free && initial <= free-debt && loss <= free-debt-initial) 6012
  return cash-debt

@[inline] def shard (ctx slot : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 64
  storeU64 buf 48 0x656c74746573
  storeU16 buf 56 0
  seed buf 0 (buf+48) 6
  seed buf 16 slot 4
  seed buf 32 (buf+56) 2
  let acc ← lookup ctx buf 3
  requireWritable acc 6028
  Govern.record acc (← loadU64 ctx 0) 88 0x51b763cb3a2c481a
  let pool := AccountView.dataPtr acc
  requireKeyEq (pool+10) (AccountView.keyPtr (← loadU64 ctx 8)) 6004
  SolanaM.require ((← loadU32 pool 42) == (← loadU32 slot 0) &&
    (← loadU16 pool 46) == 0) 6004
  return pool

@[noinline] def collectionEvent (ctx slot pool row atoms : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 264
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 245
  storeU64 e 0 0xe5da2a0dbb184db0
  storeU8 e 8 7
  memcpy (e+9) (pool+10) 32
  storeU32 e 41 (← loadU32 slot 0)
  memcpy (e+45) (← loadU64 ctx 16) 32
  storeU64 e 77 (← loadU64 pool 80)
  storeU64 e 85 atoms
  memcpy (e+93) (slot+4) 24
  memcpy (e+117) (slot+44) 32
  memcpy (e+149) (slot+28) 16
  memcpy (e+165) row 16
  memcpy (e+181) (row+48) 32
  memcpy (e+213) (pool+48) 32
  sysLogData buf 1

@[noinline] def credit (ctx slot row l : Ptr) : SolanaM Unit := do
  let pool ← shard ctx slot
  Wide.add (ctx+128) (ctx+128) (row+48)
  let charged ← ceiling (ctx+128) 1000000000000
  let atoms := charged - (← loadU64 ctx 144)
  storeU64 ctx 144 charged
  if ← Wide.less (ctx+128) (ctx+80) then
    Wide.set (row+64) 0 0
  else
    Wide.product (row+64) charged 1000000000000
    Wide.sub (row+64) (row+64) (ctx+80)
  let active ← loadU64 l 44
  let fees ← loadU64 l 52
  let settlement ← loadU64 l 60
  SolanaM.require (atoms <= active && active <= 1000000000000000 &&
    fees <= 1000000000000000-active && settlement <= 1000000000000000-active-fees) 6013
  storeU64 l 44 (active-atoms)
  storeU64 l 60 (settlement+atoms)
  Wide.add (pool+48) (pool+48) (row+48)
  Wide.add (pool+64) (pool+64) (row+64)
  SolanaM.require (!(← Wide.less (pool+48) (row+48)) && !(← Wide.less (pool+64) (row+64))) 6010
  bump pool 80
  collectionEvent ctx slot pool row atoms

@[noinline] def applyRow (ctx slot row l : Ptr) : SolanaM Unit := do
  if !(← Wide.zero (row+48)) then credit ctx slot row l
  memcpy (slot+28) row 48

@[noinline] def plan4 (ctx slot row n i : Ptr) : SolanaM Unit := do
  if n <= i then return ()
  if i != 0 then SolanaM.require ((← loadU32 (slot-96) 0) < (← loadU32 slot 0)) 6012
  prepare ctx slot row
  if n <= i+1 then return ()
  SolanaM.require ((← loadU32 slot 0) < (← loadU32 slot 96)) 6012
  prepare ctx (slot+96) (row+80)
  if n <= i+2 then return ()
  SolanaM.require ((← loadU32 slot 96) < (← loadU32 slot 192)) 6012
  prepare ctx (slot+192) (row+160)
  if n <= i+3 then return ()
  SolanaM.require ((← loadU32 slot 192) < (← loadU32 slot 288)) 6012
  prepare ctx (slot+288) (row+240)

@[noinline] def apply4 (ctx slot row l n : Ptr) : SolanaM Unit := do
  if n == 0 then return ()
  applyRow ctx slot row l
  if n == 1 then return ()
  applyRow ctx (slot+96) (row+80) l
  if n == 2 then return ()
  applyRow ctx (slot+192) (row+160) l
  if n == 3 then return ()
  applyRow ctx (slot+288) (row+240) l

@[noinline] def start (ctx cursor count : Ptr) : SolanaM Unit := do
  SolanaM.require (count <= 64) 6011
  storeU64 ctx 24 count
  storeU64 ctx 32 0
  storeU64 ctx 152 cursor
  check ((← getClock (ctx+40)) == 0)
  Wide.set (ctx+80) 0 0
  Wide.set (ctx+96) 0 0
  Wide.set (ctx+112) 0 0
  Wide.set (ctx+128) 0 0
  storeU64 ctx 144 0

@[noinline] def cross (ctx m l amount n : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 78) == 1 && (← loadU8 m 79) == 0 && n <= 16) 6006
  let slot := m+154
  let row := ctx+160
  plan4 ctx slot row n 0
  plan4 ctx (slot+384) (row+320) n 4
  plan4 ctx (slot+768) (row+640) n 8
  plan4 ctx (slot+1152) (row+960) n 12
  let available ← admit ctx (← loadU64 m 83) (← loadU64 m 91) amount
  apply4 ctx slot row l n
  if n > 4 then apply4 ctx (slot+384) (row+320) l (n-4)
  if n > 8 then apply4 ctx (slot+768) (row+640) l (n-8)
  if n > 12 then apply4 ctx (slot+1152) (row+960) l (n-12)
  finish ctx
  storeU64 m 83 available

end Program.Collect
