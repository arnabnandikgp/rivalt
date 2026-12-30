import MakerExitWrite

/-! Retire the maker registration and its margin. Both PDA checks use the
registration ID. Store nothing until every precondition succeeds. -/
namespace Program.MakerExit
open LeanSVM Program.Owner

@[inline] def header (acc pid size disc : Ptr) : SolanaM Unit := do
  requireNonDup acc 2040
  requireWritable acc 2000
  requireKeyEq (AccountView.ownerPtr acc) pid Err.illegalOwner
  check ((← AccountView.dataLen acc) == size)
  check ((← loadU64 (AccountView.dataPtr acc) 0) == disc)

@[noinline] def registration (o a b pid : Ptr) : SolanaM Unit := do
  header a pid 215 0x420dd5c7976ac4e7
  let r := AccountView.dataPtr a
  let buf ← stackAlloc 88
  storeU64 buf 48 0x72656b616d
  seed buf 0 (buf+48) 5
  seed buf 16 (r+10) 4
  seed buf 32 (r+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr a) Err.invalidSeeds
  requireKeyEq (r+78) (AccountView.keyPtr b) 2001
  requireKeyEq (r+46) (AccountView.keyPtr o) 2001
  SolanaM.require ((← loadU8 r 8) == 7 && (← loadU8 r 214) == 1) 6014

@[noinline] def margin (o a b pid : Ptr) : SolanaM Unit := do
  header b pid 1698 0x30a1c450c38e1198
  let m := AccountView.dataPtr b
  let r := AccountView.dataPtr a
  let k := AccountView.keyPtr o
  let buf ← stackAlloc 104
  storeU64 buf 64 0x6e696772616d
  seed buf 0 (buf+64) 6
  seed buf 16 k 32
  seed buf 32 (r+10) 4
  seed buf 48 (m+9) 1
  SolanaM.require ((← createProgramAddress buf 4 pid (buf+72)) == 0) Err.invalidSeeds
  requireKeyEq (buf+72) (AccountView.keyPtr b) Err.invalidSeeds
  requireKeyEq (m+42) k 2001
  SolanaM.require ((← loadU8 m 8) == 7 && (← loadU8 m 79) == 1 &&
    (← loadU8 m 82) == 0) 6014
  requireKeyEq (m+10) (r+14) 6014
  check ((← loadU32 m 150) <= 16)

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,a,b,ix,pid) ← Input.parse3 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x5713bdd3dae2a020)
  requireSigner o
  requireNonDup b 2040
  registration o a b pid
  margin o a b pid
  SolanaM.require (count == 3) 6000
  MakerExitWrite.close (AccountView.dataPtr a) (AccountView.dataPtr b)

end Program.MakerExit
