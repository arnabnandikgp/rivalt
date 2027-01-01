import ProducerEnroll
import Fund

/-! Local individual order preparation. The signed identifier reserves a
vacant record. Position, terms and any reservation are set by placement. -/
namespace Program.OrderStart
open LeanSVM Owner

def authority (x m now : Ptr) : SolanaM Unit := do
  let owner ← pubkeyEq x (m+42)
  let delegate ← pubkeyEq x (m+109)
  let expiry ← loadU64 m 141
  let flags ← loadU8 m 149
  SolanaM.require (owner || (delegate && (flags &&& 1) == 1 && Fund.signedLess now expiry)) 6001

@[noinline] def grant (x m : Ptr) : SolanaM Unit := do
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  authority x m (← loadU64 clock 32)

@[noinline] def allocate (payer ma dst sys pid ix : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x676e6974736572
  seed buf 0 (buf+145) 7
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (ix+8) 8
  let b ← MakerInit.derive dst pid buf 3
  Create.invoke payer dst sys pid 390 buf
  return b

@[noinline] def marginKey (ma pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr ma
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  seed buf 0 (buf+64) 6
  seed buf 16 (a+42) 32
  seed buf 32 (a+74) 4
  seed buf 48 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+72)) == 0) Err.invalidSeeds
  requireKeyEq (buf+72) (AccountView.keyPtr ma) Err.invalidSeeds

def current (m : Ptr) : SolanaM Unit := do
  SolanaM.require ((← loadU8 m 8) == 7 && (← loadU8 m 82) == 0 && (← loadU8 m 79) == 0) 6006

@[noinline] def write (ma dst ix : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init dst 0x68becf5a2b41977d b
  let a := AccountView.dataPtr dst
  memcpy (a+10) (AccountView.keyPtr ma) 32
  memcpy (a+42) (ix+8) 8

def headers (payer ma dst sys pid : Ptr) : SolanaM Unit := do
  requireSigner payer
  requireWritable payer Err.missingRequiredSignature
  FirmPublish.header ma pid 1698 0x30a1c450c38e1198
  Owner.check ((← loadU32 (AccountView.dataPtr ma) 150) <= 16)
  requireNonDup dst 2040
  let marker ← rawLoadU8 sys
  requireNonDup sys (if marker == 1 then 2007 else 2040)

@[noinline] def run (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (payer,ma,dst,sys,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 16) Err.invalidInstructionData
  Owner.check ((← loadU64 ix.ptr 0) == 0xd2e9f78f79487bcd)
  headers payer ma dst sys pid
  let b ← allocate payer ma dst sys pid ix.ptr
  marginKey ma pid
  current (AccountView.dataPtr ma)
  if count == 4 then
    SolanaM.require (height == 1) 6025
    grant (AccountView.keyPtr payer) (AccountView.dataPtr ma)
    SolanaM.require ((← loadU8 (AccountView.dataPtr ma) 78) == 1) 6006
    write ma dst ix.ptr b
  else
    SolanaM.require (count <= 255) 6000
    CreateWire.extra sys (count-4).toUInt8.toUInt64 2 0 0

end Program.OrderStart
