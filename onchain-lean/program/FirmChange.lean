import MakerExit

/-! Firm publication administration. Repricing preserves generation,
depth epoch, terms and expiry. Revocation does not need a live clock. -/
namespace Program.FirmChange
open LeanSVM Program.Owner

@[noinline] def publication (a pid : Ptr) : SolanaM Unit := do
  MakerExit.header a pid 1750 0x682b5532f0d36bfc
  let b := AccountView.dataPtr a
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6d726966
  seed buf 0 (buf+48) 4
  seed buf 16 (b+10) 32
  seed buf 32 (b+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr a) Err.invalidSeeds
  SolanaM.require ((← loadU8 b 8) == 7) 6004

@[noinline] def revoke (who b ix : Ptr) : SolanaM Unit := do
  let owner ← pubkeyEq who (b+42)
  let seq ← loadU64 b 114
  let expected ← loadU64 ix 8
  SolanaM.require ((← loadU8 b 186) == 1 && owner && seq == expected) 6014
  let generation ← loadU64 b 106
  SolanaM.require (generation != 0xffffffffffffffff && seq != 0xffffffffffffffff) 6010
  storeU64 b 106 (generation+1)
  storeU64 b 114 (seq+1)
  storeU8 b 186 0

@[noinline] def price (who b ix clk : Ptr) : SolanaM Unit := do
  let owner ← pubkeyEq who (b+42)
  let updater ← pubkeyEq who (b+74)
  let slot ← loadU64 clk 0
  let time ← loadU64 clk 32
  let seq ← loadU64 b 114
  let expected ← loadU64 ix 8
  let anchor ← loadU64 ix 16
  let endTime ← loadU64 b 178
  SolanaM.require ((← loadU8 b 186) == 1 && seq == expected && (owner || updater) &&
    slot < (← loadU64 b 170) &&
    (endTime ^^^ 0x8000000000000000) > (time ^^^ 0x8000000000000000) &&
    (← loadU64 b 138) <= anchor && anchor <= (← loadU64 b 146)) 6014
  SolanaM.require (seq != 0xffffffffffffffff) 6010
  storeU64 b 114 (seq+1)
  storeU64 b 130 anchor
  storeU64 b 154 slot
  storeU64 b 162 time

def reprice (who b ix : Ptr) : SolanaM Unit := do
  let clk ← stackAlloc 40
  check ((← getClock clk) == 0)
  price who b ix clk

def prepare (o a pid len count : Ptr) (move : Bool) : SolanaM Unit := do
  requireSigner o
  publication a pid
  SolanaM.require (len >= (if move then 24 else 16)) Err.invalidInstructionData
  SolanaM.require (count == 2) 6000

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (o,a,ix,pid) ← Input.parse2 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  let tag ← loadU64 ix.ptr 0
  let move := tag == 0x0f9ddd0be2991629
  SolanaM.require (move || tag == 0x6ba780151cd99aea) Err.invalidInstructionData
  prepare o a pid ix.len count move
  if move then
    reprice (AccountView.keyPtr o) (AccountView.dataPtr a) ix.ptr
  else
    revoke (AccountView.keyPtr o) (AccountView.dataPtr a) ix.ptr

end Program.FirmChange
