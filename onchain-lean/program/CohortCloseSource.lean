import CohortCloseAccounts

namespace Program.CohortCloseSource
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open CohortCloseAccounts (writer)
open AccountView (ownerPtr isExecutable dataLen)

/-- Three cell locations can share a page. Every remaining account must be used. -/
@[inline] def unique (a : Ptr) : SolanaM Unit := do
  let k ← rawLoadU8 a
  requireNonDup a (if writer k then 2040 else if k >= 23 then 6008 else 6022)

@[noinline] def aliases (first n : Ptr) : SolanaM Unit := do
  SolanaM.require (n <= 64) 6011
  SolanaM.require (n > 0) 6022
  unique first
  if n > 1 then
    let second ← nextCursor first
    unique second
    if n > 2 then unique (← nextCursor second)
  SolanaM.require (n <= 3) 6028

@[noinline] def selected (risk ly ex ix : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 risk 213) == 0 && (← loadU64 risk 214) == (← loadU64 ix 68)) 6020
  SolanaM.require ((← loadU64 ex 108) == (← loadU64 ix 76)) 6023
  SolanaM.require ((← loadU64 ix 52) == 1 && (← loadU8 ix 51) < 64 && (← loadU8 ix 42) <= 1 &&
    (← loadU16 ix 40) < (← loadU16 ly 54)) 6021

@[noinline] def live (st risk c : Ptr) : SolanaM Ptr := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let slot ← loadU64 clock 0
  let now ← loadU64 clock 32
  let last ← loadU64 c 110
  SolanaM.require (now < 0x8000000000000000 && (last == 0 || Fund.signedLess now last)) 6038
  TradeSnapshot.verify st risk slot now
  return slot

@[noinline] def lookup (pid first n m ix : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 128
  storeU32 buf 80 0x6b636974
  seed buf 0 (buf+80) 4
  seed buf 16 (m+42) 4
  seed buf 32 (ix+42) 1
  seed buf 48 (ix+40) 2
  seed buf 64 (ix+43) 8
  check ((← tryFindProgramAddress buf 5 pid (buf+88) (buf+120)) == 0)
  requireKeyEq (buf+88) (ix+8) 6021
  let left ← Collect.seek first (ix+8) n
  SolanaM.require (left > 0 && left <= n) 6022
  let acc ← inputAddr (← Input.skipAccounts first (n-left)) 88
  requireWritable acc 6028
  requireKeyEq (ownerPtr acc) pid 6022
  SolanaM.require (!(← isExecutable acc)) 6022
  SolanaM.require ((← dataLen acc) == 4393) 6021
  let p := dataPtr acc
  SolanaM.require ((← loadU64 p 0) == 0x8340c5cf9cc3b1ee && (← loadU8 p 8) == 7 &&
    (← loadU8 p 9) == (← loadU8 buf 120) && (← loadU32 p 10) == (← loadU32 m 42) &&
    (← loadU8 p 14) == (← loadU8 ix 42) && (← loadU16 p 15) == (← loadU16 ix 40) &&
    (← loadU64 p 17) == (← loadU64 ix 43) && (← loadU64 p 25) == 1) 6021
  return n-left

@[noinline] def frozen (p ix ex : Ptr) : SolanaM Unit := do
  let i := (← loadU8 ix 51).toUInt64
  SolanaM.require (i < 64) 6021
  let cell := p+41+i*60
  let bit := (← loadU64 p 33) &&& (1 <<< i)
  let count ← loadU32 cell 0
  SolanaM.require ((bit == 0) == (count == 0)) 6021
  SolanaM.require (count != 0 && (← loadU64 cell 4) == (← loadU64 ix 60)) 6023
  SolanaM.require (!((← loadU8 ex 81) == 1 && (← loadU16 ex 79) == (← loadU16 ix 40) &&
    (← loadU8 ex 82) == (← loadU8 ix 42) && (← loadU64 ex 83) == (← loadU64 ix 43) &&
    (← loadU8 ex 91) == (← loadU8 ix 51) && (← loadU64 ex 92) == 1 &&
    (← loadU64 ex 100) == (← loadU64 ix 60))) 6008

@[inline] def history (d m ip r g ix : Ptr) : SolanaM Unit := do
  memcpy (dataPtr r+10) (keyPtr d) 32
  memcpy (dataPtr r+42) (dataPtr m+42) 4
  memcpy (dataPtr r+46) (ix+8) 60
  memcpy (dataPtr r+106) (keyPtr ip) 32
  memcpy (dataPtr g+10) (keyPtr r) 32

@[noinline] def capture (r p ly risk slot : Ptr) : SolanaM Unit := do
  let i := (← loadU8 r 89).toUInt64
  SolanaM.require (i < 64) 6021
  Wide.product (r+138) (← loadU64 ly 46) 1000000
  Wide.product (r+154) (← loadU64 risk 135) 1000000
  memcpy (r+170) (risk+181) 16
  memcpy (r+186) (risk+177) 4
  memcpy (r+190) (risk+197) 8
  memcpy (r+198) (risk+214) 8
  storeU64 r 206 slot
  memcpy (r+214) (p+41+i*60) 60
  storeU64 r 274 (← loadU64 p (3881+8*i))

@[noinline] def retire (p r : Ptr) : SolanaM Unit := do
  let i := (← loadU8 r 89).toUInt64
  SolanaM.require (i < 64) 6021
  let cell := p+41+i*60
  let generation ← loadU64 cell 4
  SolanaM.require (generation != 0xffffffffffffffff) 6010
  storeU64 p 33 ((← loadU64 p 33) &&& ((0xffffffffffffffff : UInt64) - (1 <<< i)))
  storeU32 cell 0 0
  storeU64 cell 4 (generation+1)
  Wide.set (cell+12) 0 0
  Wide.set (cell+28) 0 0
  Wide.set (cell+44) 0 0
  storeU64 p (3881+8*i) 0

end Program.CohortCloseSource
