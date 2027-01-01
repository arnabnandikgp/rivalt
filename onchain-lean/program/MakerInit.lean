import MakerCurve
import CreateWire

namespace Program.MakerInit
open LeanSVM Owner

@[noinline] def emit (book : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr book
  let buf ← stackAlloc 664
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 646
  storeU64 e 0 0x0c7794cad156a32d
  storeU8 e 8 1
  memcpy (e+9) (AccountView.keyPtr book) 32
  memcpy (e+41) (b+42) 96
  memcpy (e+137) (b+10) 32
  memcpy (e+169) (b+182) 8
  memcpy (e+177) (b+142) 40
  memcpy (e+217) (b+190) 429
  sysLogData buf 1

@[noinline] def write (owner book price ix : Ptr) (bb pb : UInt8) : SolanaM Unit := do
  let b := AccountView.dataPtr book
  let a := AccountView.dataPtr price
  storeU64 b 0 0xde553e5b23792279
  storeU8 b 8 1
  storeU8 b 9 bb
  memcpy (b+10) (AccountView.keyPtr owner) 32
  memcpy (b+42) (ix+40) 64
  memcpy (b+106) (ix+8) 32
  memcpy (b+138) (ix+104) 4
  memcpy (b+142) (ix+537) 40
  storeU64 b 182 1
  memcpy (b+190) (ix+108) 429
  storeU64 a 0 0x4b2724533d7f6b32
  storeU8 a 8 1
  storeU8 a 9 pb
  memcpy (a+10) (AccountView.keyPtr book) 32
  emit book

@[noinline] def configure (owner book price ix : Ptr) (bb pb : UInt8) : SolanaM Unit := do
  SolanaM.require ((← Create.nonzero (ix+8)) && (← Create.nonzero (ix+40)) &&
    (← Create.nonzero (ix+72))) 6001
  MakerCurve.validate (ix+108)
  MakerCurve.updater (ix+537) (← loadU64 ix 569)
  write owner book price ix bb pb

@[inline] def derive (dst pid seeds count : Ptr) : SolanaM UInt8 := do
  check (count <= 5)
  check ((← tryFindProgramAddress seeds count pid (seeds+112) (seeds+144)) == 0)
  requireKeyEq (seeds+112) (AccountView.keyPtr dst) Err.invalidSeeds
  seed seeds (count*16) (seeds+144) 1
  seed seeds 96 seeds (count+1)
  loadU8 seeds 144

@[noinline] def newBook (owner book sys pid ix : Ptr) : SolanaM UInt8 := do
  Create.fresh owner book sys
  let seeds ← stackAlloc 160
  storeU32 seeds 145 0x6b6f6f62
  seed seeds 0 (seeds+145) 4
  seed seeds 16 (AccountView.keyPtr owner) 32
  seed seeds 32 (ix+8) 32
  let bump ← derive book pid seeds 3
  Create.invoke owner book sys pid 619 seeds
  return bump

@[noinline] def newPrice (owner book price sys pid : Ptr) : SolanaM UInt8 := do
  Create.fresh owner price sys
  let seeds ← stackAlloc 160
  storeU64 seeds 145 0x6563697270
  seed seeds 0 (seeds+145) 5
  seed seeds 16 (AccountView.keyPtr book) 32
  let bump ← derive price pid seeds 2
  Create.invoke owner price sys pid 82 seeds
  return bump

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 4) Err.notEnoughAccountKeys
  let (owner,book,price,sys,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x67c2135b12fbdaaf)
  SolanaM.require (ix.len >= 40) Err.invalidInstructionData
  let bb ← newBook owner book sys pid ix.ptr
  let pb ← newPrice owner book price sys pid
  SolanaM.require (ix.len >= 577) Err.invalidInstructionData
  if count == 4 then configure owner book price ix.ptr bb pb
  else CreateWire.extra sys (count-4) 1 2 0

end Program.MakerInit
