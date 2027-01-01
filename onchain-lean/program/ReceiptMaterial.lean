import ReceiptMaterialPlan

namespace Program.ReceiptMaterial
open LeanSVM Owner
open AccountView (keyPtr dataPtr nextCursor)
open ReceiptFinalWords (Pair)
open ReceiptMaterialPlan

@[inline] def removed (ip rec r : Ptr) (q w cash : Pair) : SolanaM Unit := do
  let buf ← stackAlloc 184
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 163
  storeU64 e 0 0x69ba7d4503072022
  storeU8 e 8 7
  memcpy (e+9) (dataPtr r+10) 36
  memcpy (e+45) (dataPtr r+78) 2
  memcpy (e+47) (keyPtr ip) 32
  memcpy (e+79) (dataPtr rec+108) 8
  storeU8 e 87 1
  memcpy (e+88) (dataPtr r+80) 10
  storeU64 e 98 1
  memcpy (e+106) (dataPtr r+98) 8
  storeU64 e 114 q.lo
  storeU64 e 122 q.hi
  storeU64 e 130 w.lo
  storeU64 e 138 w.hi
  storeU64 e 146 cash.lo
  storeU64 e 154 cash.hi
  storeU8 e 162 0
  sysLogData buf 1

@[inline] def settled (ip r g : Ptr) (q x : Pair) : SolanaM Unit := do
  let buf ← stackAlloc 248
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 225
  storeU64 e 0 0xd89a3229313b32ea
  storeU8 e 8 7
  memcpy (e+9) (dataPtr r+10) 36
  memcpy (e+45) (keyPtr r) 32
  memcpy (e+77) (keyPtr ip) 32
  storeU64 e 109 q.lo
  storeU64 e 117 (credit x).lo
  storeU64 e 125 (credit x).hi
  storeU64 e 133 (cancelled x).lo
  storeU64 e 141 (cancelled x).hi
  memcpy (e+149) (dataPtr g+46) 16
  memcpy (e+165) (dataPtr g+42) 4
  memcpy (e+169) (dataPtr g+95) 8
  storeU64 e 177 x.neg.lo
  storeU64 e 185 x.neg.hi
  storeU64 e 193 (credit x).neg.lo
  storeU64 e 201 (credit x).neg.hi
  storeU64 e 209 (cancelled x).neg.lo
  storeU64 e 217 (cancelled x).neg.hi
  sysLogData buf 1

@[inline] def write (ma ip rec l g res count whole dust : Ptr) (x : Pair) : SolanaM Unit := do
  balance (dataPtr ma) count whole
  position (dataPtr ip) count whole dust
  unindex (dataPtr rec)
  ledger (dataPtr l) whole
  post (dataPtr g) x
  retain (dataPtr res) count dust

@[inline] def issue (ma ip rec l r g res count whole dust : Ptr) (q w cash x : Pair) :
    SolanaM Unit := do
  admit (dataPtr ma) (dataPtr ip) (dataPtr rec) (dataPtr l) (dataPtr g) count whole
  write ma ip rec l g res count whole dust x
  removed ip rec r q w cash
  settled ip r g q x

@[inline] def settle (ma ip rec l r g res count : Ptr) : SolanaM Unit := do
  ReceiptFinalInterval.active (dataPtr r) (dataPtr g)
  let q := Pair.signed (← loadU64 (dataPtr ip) 57)
  let cash ← funds (dataPtr ip)
  let w ← weight (dataPtr ip) cash
  member (dataPtr ip) (dataPtr r) q w
  let x ← valuation (dataPtr r) q w
  progress (dataPtr r) (dataPtr g) x
  let old ← prior (dataPtr res) count
  issue ma ip rec l r g res count (ReceiptFinalPlan.refund (credit x) old)
    (ReceiptFinalPlan.carry (credit x) old) q w cash x

@[noinline] def parse (input count pid : Ptr) : SolanaM Unit := do
  let d := Input.firstAccount input
  let m ← nextCursor d
  let ma ← nextCursor m
  let ip ← nextCursor ma
  let rec ← nextCursor ip
  let l ← nextCursor rec
  let r ← nextCursor l
  let g ← nextCursor r
  let res ← nextCursor g
  ReceiptMaterialAccounts.prepare d m ma ip rec l r g res count pid
  settle ma ip rec l r g res count

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) count
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  SolanaM.require ((← rawLoadU64 (after+8)) == 0xdc3a328146359660) Err.invalidInstructionData
  SolanaM.require (count >= 8) Err.notEnoughAccountKeys
  SolanaM.require (count <= 9) 6028
  parse input count (after+8+len)

end Program.ReceiptMaterial
