import PlacementHeaders

/-! The two legacy address roles share the same seed encoding. Only a
packed creation consumes the address as a remaining-account witness. -/
namespace Program.PlacementAddresses
open LeanSVM Owner

@[inline] def legacy (key pid margin id : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 56
  storeU64 buf 48 0x676e6974736572
  seed buf 0 (buf+48) 7
  seed buf 16 margin 32
  seed buf 32 id 8
  check ((← tryFindProgramAddress buf 3 pid key (key+32)) == 0)
  loadU8 key 32

@[inline] def page (key pid margin position number : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 80
  storeU64 buf 64 0x765f73726564726f
  storeU8 buf 72 49
  seed buf 0 (buf+64) 9
  seed buf 16 margin 32
  seed buf 32 position 32
  seed buf 48 number 1
  check ((← tryFindProgramAddress buf 4 pid key (key+32)) == 0)
  loadU8 key 32

@[noinline] def isolated (pid margin ip financial : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 112
  storeU64 buf 64 0x6f7369
  seed buf 0 (buf+64) 3
  seed buf 16 margin 32
  seed buf 32 (ip+53) 4
  seed buf 48 (ip+42) 2
  check ((← tryFindProgramAddress buf 4 pid (buf+72) (buf+104)) == 0)
  requireKeyEq (buf+72) financial 6023

@[noinline] def destination (acc pid : Ptr) (packed : Bool) : SolanaM Unit := do
  requireNonDup acc 2040
  requireWritable acc
  requireKeyEq (AccountView.ownerPtr acc) pid 6004
  SolanaM.require (!(← AccountView.isExecutable acc) &&
    (← AccountView.dataLen acc) == (if packed then 6349 else 390)) 6004

@[noinline] def isolatedRecord (layout r : Ptr) : SolanaM Unit := do
  let i ← loadU8 r 81
  SolanaM.require ((← loadU32 r 75) == (← loadU32 layout 42) &&
    (← loadU16 r 79) < (← loadU16 layout 54)) 6023
  if i == 2 then
    SolanaM.require ((← loadU64 r 92) == 0 && (← loadU64 r 100) == 0) 6023
  else SolanaM.require (i == 0) 6023

end Program.PlacementAddresses
