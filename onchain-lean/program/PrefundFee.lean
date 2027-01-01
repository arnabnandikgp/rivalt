import Prefund
import FeeOpen

/-! Single fee-counter entry for the fresh and already-funded paths.
Both check Market and shard after the System calls. -/
namespace Program.PrefundFee
open LeanSVM Owner

@[inline] def system (sys : Ptr) : SolanaM Unit := do
  let k := AccountView.keyPtr sys
  let a ← loadU64 k 0
  let b ← loadU64 k 8
  let c ← loadU64 k 16
  let d ← loadU64 k 24
  SolanaM.require ((a ||| b ||| c ||| d) == 0) 2007
  check (← AccountView.isExecutable sys)

@[noinline] def provision (payer market dst sys pid ix current : Ptr) : SolanaM UInt8 := do
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e756f635f656566
  storeU32 buf 153 0x726574
  seed buf 0 (buf+145) 11
  seed buf 16 (AccountView.keyPtr market) 32
  seed buf 32 (ix+8) 1
  let b ← MakerInit.derive dst pid buf 3
  Prefund.invoke payer dst sys pid 59 buf current
  return b

@[inline] def allocate (payer market dst sys pid ix : Ptr) : SolanaM UInt8 := do
  let current ← AccountView.lamports dst
  if current == 0 then FeeOpen.allocate payer market dst sys pid ix
  else
    system sys
    provision payer market dst sys pid ix current

@[inline] def body (payer market dst sys pid ix count : Ptr) : SolanaM Unit := do
  let b ← allocate payer market dst sys pid ix
  FeeOpen.finish market dst sys pid ix count b

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (payer,market,dst,sys,ix,pid) ← Input.parse4 input
  SolanaM.require (ix.len >= 9) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x5ad611bbac9d9d7f)
  FeeOpen.headers payer market dst sys pid
  body payer market dst sys pid ix.ptr count

end Program.PrefundFee
