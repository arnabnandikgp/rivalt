import ProducerEnroll

/-! Schema 7, local-unified. This entry handles an unused, empty
System destination. The market address and version, remaining list
and shard range are checked after the provisional allocation. -/
namespace Program.FeeOpen
open LeanSVM Owner

/-- The typed Market decoder permits a suffix. The first eight bytes
must still hold the account discriminator. -/
@[inline] def listing (p pid : Ptr) : SolanaM Unit := do
  requireNonDup p 2040
  requireKeyEq (AccountView.ownerPtr p) pid Err.illegalOwner
  let n ← AccountView.dataLen p
  SolanaM.require (n >= 8) Err.accountDataTooSmall
  check (n >= 83)
  check ((← loadU64 (AccountView.dataPtr p) 0) == 0x9ac6e30037d5bedb)

def headers (payer market dst sys pid : Ptr) : SolanaM Unit := do
  requireSigner payer
  requireWritable payer Err.missingRequiredSignature
  listing market pid
  requireNonDup dst 2040
  let marker ← rawLoadU8 sys
  requireNonDup sys (if marker == 1 then 2007 else 2040)

/-- Anchor's Program<System> uses 2007 for a different program ID. -/
@[inline] def fresh (dst sys : Ptr) : SolanaM Unit := do
  requireNonDup dst
  requireNonDup sys
  let k := AccountView.keyPtr sys
  let a ← loadU64 k 0
  let b ← loadU64 k 8
  let c ← loadU64 k 16
  let d ← loadU64 k 24
  SolanaM.require ((a ||| b ||| c ||| d) == 0) 2007
  check (← AccountView.isExecutable sys)
  requireKeyEq (AccountView.ownerPtr dst) (AccountView.keyPtr sys)
  check ((← AccountView.lamports dst) == 0)
  check ((← AccountView.dataLen dst) == 0)
  check (!(← AccountView.isExecutable dst))

@[noinline] def allocate (payer market dst sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e756f635f656566
  storeU32 buf 153 0x726574
  seed buf 0 (buf+145) 11
  seed buf 16 (AccountView.keyPtr market) 32
  seed buf 32 (ix+8) 1
  let b ← MakerInit.derive dst pid buf 3
  Create.invoke payer dst sys pid 59 buf
  return b

@[noinline] def address (market pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr market
  let buf ← stackAlloc 88
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 (a+42) 4
  seed buf 32 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr market) Err.invalidSeeds

@[noinline] def write (market dst ix : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init dst 0x1e6c9e98d01fc90f b
  let a := AccountView.dataPtr dst
  memcpy (a+10) (ix+8) 1
  memcpy (a+11) (AccountView.keyPtr market) 32

@[inline] def finish (market dst sys pid ix count : Ptr) (b : UInt8) : SolanaM Unit := do
  address market pid
  SolanaM.require ((← loadU8 (AccountView.dataPtr market) 8) == 7) 6004
  if count == 4 then
    SolanaM.require ((← loadU8 ix 8) < 4) 6011
    write market dst ix b
  else
    SolanaM.require (count <= 255) 6000
    CreateWire.extra sys (count-4).toUInt8.toUInt64 2 0 0

@[inline] def body (payer market dst sys pid ix count : Ptr) : SolanaM Unit := do
  let b ← allocate payer market dst sys pid ix
  finish market dst sys pid ix count b

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (payer,market,dst,sys,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 9) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x5ad611bbac9d9d7f)
  headers payer market dst sys pid
  body payer market dst sys pid ix.ptr count

end Program.FeeOpen
