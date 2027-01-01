import Prefund

namespace Program.JournalOpen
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

def headers (g c d m i y z pid : Ptr) : SolanaM Unit := do
  requireSigner g
  requireWritable g Err.missingRequiredSignature
  record c pid 42 0x288348732b65272d
  record d pid 82 0x1b7329923fe7bfa7
  record m pid 83 0x9ac6e30037d5bedb
  record i pid 92 0xe1970b03a7939a88
  requireNonDup y 2040
  let marker ← rawLoadU8 z
  requireNonDup z (if marker == 0 || marker == 5 then 2040 else 2007)
  SolanaM.require (!(← Create.nonzero (AccountView.keyPtr z))) 2007
  SolanaM.require (← AccountView.isExecutable z) 2007

/-- One fresh System CreateAccount. The final two seed bytes are the
little-endian shard index zero, separate from the journal tag. -/
@[noinline] def allocate (g d m y z pid : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh y z
  let buf ← stackAlloc 160
  storeU64 buf 145 0x72756f6a5f736e69
  storeU32 buf 153 0x6c616e
  storeU32 buf 156 0
  seed buf 0 (buf+145) 11
  seed buf 16 (AccountView.keyPtr d) 32
  seed buf 32 (AccountView.dataPtr m+42) 4
  seed buf 48 (buf+156) 2
  let bump ← MakerInit.derive y pid buf 4
  Create.invoke g y z pid 204 buf
  return bump

/-- System tops up only the missing lamports, then allocates and assigns
the PDA. An already occupied address can fail after a transfer. -/
@[noinline] def prefunded (g d m y z pid current : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x72756f6a5f736e69
  storeU32 buf 153 0x6c616e
  storeU32 buf 156 0
  seed buf 0 (buf+145) 11
  seed buf 16 (AccountView.keyPtr d) 32
  seed buf 32 (AccountView.dataPtr m+42) 4
  seed buf 48 (buf+156) 2
  let bump ← MakerInit.derive y pid buf 4
  Prefund.invoke g y z pid 204 buf current
  return bump

def create (g d m y z pid : Ptr) : SolanaM UInt8 := do
  let current ← AccountView.lamports y
  if current == 0 then allocate g d m y z pid
  else prefunded g d m y z pid current

@[noinline] def market (d m pid : Ptr) : SolanaM Unit := do
  let p := AccountView.dataPtr m
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (p+42) 4
  seed buf 32 (p+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr m) Err.invalidSeeds
  requireKeyEq (p+10) (AccountView.keyPtr d) 2001
  SolanaM.require ((← loadU8 p 8) == 7) 6004

@[noinline] def insurance (m i pid : Ptr) : SolanaM Unit := do
  let p := AccountView.dataPtr i
  let buf ← stackAlloc 88
  storeU32 buf 48 0x736e69
  seed buf 0 (buf+48) 3
  seed buf 16 (AccountView.dataPtr m+42) 4
  seed buf 32 (p+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr i) Err.invalidSeeds
  requireKeyEq (p+10) (AccountView.keyPtr m) 2001
  SolanaM.require ((← loadU8 p 8) == 7) 6004

def parents (g c d m i pid : Ptr) : SolanaM Unit := do
  FirmEnroll.protocol g c pid
  ProducerEnroll.domain d pid
  market d m pid
  insurance m i pid

@[noinline] def write (d m i y ix : Ptr) (bump : UInt8) : SolanaM Unit := do
  Create.init y 0x94bbb0cb5d3e1bf2 bump
  let a := AccountView.dataPtr y
  memcpy (a+10) (AccountView.keyPtr d) 32
  memcpy (a+42) (AccountView.keyPtr m) 32
  memcpy (a+74) (AccountView.keyPtr i) 32
  storeU16 a 106 0
  memcpy (a+108) (ix+8) 8

def finish (d m i y z ix len count : Ptr) (bump : UInt8) : SolanaM Unit := do
  SolanaM.require (len >= 16) Err.invalidInstructionData
  if count == 7 then
    SolanaM.require ((← loadU64 ix 8) <= 1000000000000000) 6009
    write d m i y ix bump
  else
    SolanaM.require (count <= 255) 6000
    CreateWire.extra z (count-7).toUInt8.toUInt64 5 0 0

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (g,c,d,m,i,y,z,ix,pid) ← Input.parse7 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  SolanaM.require ((← loadU64 ix.ptr 0) == 0xf5661f66b83c8bf5) Err.invalidInstructionData
  headers g c d m i y z pid
  let b ← create g d m y z pid
  parents g c d m i pid
  finish d m i y z ix.ptr ix.len count b

end Program.JournalOpen
