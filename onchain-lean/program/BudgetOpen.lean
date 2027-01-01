import Prefund

namespace Program.BudgetOpen
open LeanSVM Owner

/-- Local unified profile. The parent decoders accept a Borsh suffix.
Read a duplicate marker before any field of a compact account. -/
@[noinline] def record (p pid size tag : Ptr) : SolanaM Unit := do
  let marker ← rawLoadU8 p
  requireNonDup p (if marker == 0 then 2040 else Err.invalidAccountData)
  requireKeyEq (AccountView.ownerPtr p) pid Err.illegalOwner
  let n ← AccountView.dataLen p
  SolanaM.require (n >= 8) Err.accountDataTooSmall
  check (n >= size)
  check ((← loadU64 (AccountView.dataPtr p) 0) == tag)

def headers (g c m y z pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireWritable g Err.missingRequiredSignature
  record c pid 42 0x288348732b65272d
  record m pid 83 0x9ac6e30037d5bedb
  requireNonDup y 2040
  let marker ← rawLoadU8 z
  requireNonDup z (if marker == 0 || marker == 3 then 2040 else 2007)
  SolanaM.require (!(← Create.nonzero (AccountView.keyPtr z))) 2007
  check (← AccountView.isExecutable z)

/-- The final seed is lane zero, encoded independently from the tag. -/
@[inline] def seeds (m : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x657275736f707865
  storeU32 buf 153 0x7061635f
  storeU64 buf 80 0
  seed buf 0 (buf+145) 12
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (buf+80) 2
  return buf

@[noinline] def empty (g m y z pid : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh y z
  let buf ← seeds m
  let bump ← MakerInit.derive y pid buf 3
  Create.invoke g y z pid 76 buf
  return bump

@[noinline] def funded (g m y z pid current : Ptr) : SolanaM UInt8 := do
  let buf ← seeds m
  let bump ← MakerInit.derive y pid buf 3
  Prefund.invoke g y z pid 76 buf current
  return bump

@[inline] def allocate (g m y z pid : Ptr) : SolanaM UInt8 := do
  let current ← AccountView.lamports y
  if current == 0 then empty g m y z pid else funded g m y z pid current

@[noinline] def address (market pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr market
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (a+42) 4
  seed buf 32 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr market) Err.invalidSeeds

@[inline] def validate (msg : Ptr) : SolanaM Unit := do
  let cap ← loadU64 msg 8
  let stress ← loadU16 msg 16
  SolanaM.require (cap > 0 && stress <= 10000) 6011

@[inline] def save (d key args : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init d 0x462906f4ce9d4e28 b
  let out := AccountView.dataPtr d
  memcpy (out+10) key 32
  memcpy (out+42) args 10
  storeU64 out 52 1
  storeU64 out 68 1

@[inline] def finish (m d msg : Ptr) (b : UInt8) : SolanaM Unit := do
  validate msg
  save d (AccountView.keyPtr m) (msg+8) b

@[noinline] def parents (g c m pid : Ptr) : SolanaM Unit := do
  FirmEnroll.protocol g c pid
  address m pid
  SolanaM.require ((← loadU8 (AccountView.dataPtr m) 8) == 7) 6004

@[noinline] def parse (input n len : Ptr) : SolanaM Unit := do
  let (g,p,m,d,y,ix,pid) ← Input.parse5 input
  headers g p m d y pid
  let b ← allocate g m d y pid
  parents g p m pid
  if n == 5 && len >= 18 then
    finish m d ix.ptr b
  else
    CreateWire.stop y (n-5) len 18 3 0 0

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  SolanaM.require (tag == 0x67f53794c667947a) Err.invalidInstructionData
  SolanaM.require (n >= 5) Err.notEnoughAccountKeys
  parse input n len

end Program.BudgetOpen
