import Owner

/-! Version-one maker publications in the local pricing profile. Both maker
identities use the program ID following the full instruction payload. -/
namespace Program.MakerPublish
open LeanSVM Program.Owner

@[inline] def record (acc pid size tag : Ptr) : SolanaM Unit := do
  requireNonDup acc
  requireKeyEq (AccountView.ownerPtr acc) pid Err.illegalOwner
  check ((← AccountView.dataLen acc) >= size)
  check ((← loadU64 (AccountView.dataPtr acc) 0) == tag)

@[noinline] def book (acc pid : Ptr) : SolanaM Unit := do
  record acc pid 619 0xde553e5b23792279
  let b := AccountView.dataPtr acc
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6b6f6f62
  seed buf 0 (buf+64) 4
  seed buf 16 (b+10) 32
  seed buf 32 (b+106) 32
  seed buf 48 (b+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+72)) == 0) Err.invalidSeeds
  requireKeyEq (buf+72) (AccountView.keyPtr acc) Err.invalidSeeds
  SolanaM.require ((← loadU8 b 8) == 1) 6001

@[noinline] def price (acc bound pid : Ptr) : SolanaM Unit := do
  record acc pid 82 0x4b2724533d7f6b32
  let a := AccountView.dataPtr acc
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6563697270
  seed buf 0 (buf+48) 5
  seed buf 16 (AccountView.keyPtr bound) 32
  seed buf 32 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr acc) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.keyPtr bound) 2001
  SolanaM.require ((← loadU8 a 8) == 1) 6001

@[noinline] def emit (bound a : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 104
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 81
  storeU64 e 0 0x8cb3c0198533b6a1
  storeU8 e 8 1
  memcpy (e+9) (AccountView.keyPtr bound) 32
  memcpy (e+41) (a+42) 40
  sysLogData buf 1

@[noinline] def update (actor bound acc ix : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr bound
  let a := AccountView.dataPtr acc
  let clock ← stackAlloc 40
  check ((← getClock clock) == 0)
  let slot ← loadU64 clock 0
  let time ← loadU64 clock 32
  let owner ← pubkeyEq (AccountView.keyPtr actor) (b+10)
  let updater ← pubkeyEq (AccountView.keyPtr actor) (b+142)
  let expiry ← loadU64 b 174
  SolanaM.require (owner || (updater && slot < expiry)) 6002
  let epoch ← loadU64 b 182
  let seq ← loadU64 a 50
  let expected ← loadU64 ix 8
  let previous ← loadU64 ix 16
  SolanaM.require (epoch == expected && seq == previous) 6003
  let anchor ← loadU64 ix 24
  SolanaM.require (time < 0x8000000000000000 && 0 < anchor && anchor <= 1000000) 6004
  SolanaM.require (seq != 0xffffffffffffffff) 6003
  storeU64 a 42 epoch
  storeU64 a 50 (seq+1)
  storeU64 a 58 anchor
  storeU64 a 66 slot
  storeU64 a 74 time
  emit bound a

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 3) Err.notEnoughAccountKeys
  let (actor,b,a,ix,pid) ← Input.parse3 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x05dbe0b8a0b6b181)
  requireSigner actor
  book b pid
  requireWritable a 2000
  price a b pid
  SolanaM.require (ix.len >= 32) Err.invalidInstructionData
  SolanaM.require (count == 3) 6000
  update actor b a ix.ptr

end Program.MakerPublish
