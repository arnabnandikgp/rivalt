import Owner

/-! Local order-page retirement. Depth is the invocation height, never an instruction byte.
The unbound executable refuses even a well-formed page. -/
namespace Program.OrderClose
open LeanSVM

def header (payer page pid : Ptr) : SolanaM Unit := do
  requireSigner payer
  requireWritable payer Err.missingRequiredSignature
  requireNonDup page 2040
  requireWritable page 2000
  requireKeyEq (AccountView.ownerPtr page) pid Err.illegalOwner
  let n ← AccountView.dataLen page
  SolanaM.require (n >= 8) Err.accountDataTooSmall
  Owner.check (n >= 109)
  Owner.check ((← loadU64 (AccountView.dataPtr page) 0) == 0xcb1bdbbd451a106e)

@[noinline] def address (page pid : Ptr) : SolanaM Unit := do
  let x := AccountView.dataPtr page
  let buf ← stackAlloc 128
  storeU64 buf 80 0x765f73726564726f
  storeU64 buf 88 49
  Owner.seed buf 0 (buf+80) 9
  Owner.seed buf 16 (x+10) 32
  Owner.seed buf 32 (x+42) 32
  Owner.seed buf 48 (x+106) 1
  Owner.seed buf 64 (x+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+96)) == 0) Err.invalidSeeds
  requireKeyEq (buf+96) (AccountView.keyPtr page) Err.invalidSeeds

/-- Only duplicates of the declared mutable accounts take precedence over
the ordinary extra-account refusal. The walk never reaches a commit. -/
def tailCode (cursor remaining : Ptr) : SolanaM Ptr := do
  if h : remaining = 0 then return 6028
  else
    if (← rawLoadU8 cursor) < 2 then return 2040
    let next ← AccountView.nextCursor cursor
    tailCode next (remaining-1)
termination_by remaining.toNat
decreasing_by
  have ne : remaining.toNat ≠ 0 := fun hz => h (UInt64.toNat_inj.mp (by rw [hz]; rfl))
  change (remaining-1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le]
  · simp; omega
  · exact UInt64.le_iff_toNat_le.mpr (by simp; omega)

def authorized (payer page count height : Ptr) : SolanaM Unit := do
  let x := AccountView.dataPtr page
  SolanaM.require ((← loadU8 x 8) == 1) 6001
  requireKeyEq (x+74) (AccountView.keyPtr payer) 6001
  if count != 2 then
    let cursor ← AccountView.nextCursor page
    SolanaM.require (count <= 255) 6028
    SolanaM.fail (← tailCode cursor (count-2).toUInt8.toUInt64)
  SolanaM.require (height == 1) 6025
  SolanaM.require ((← loadU16 x 107) == 0) 6012

def refund (payer page : Ptr) : SolanaM Unit := do
  let balance ← AccountView.lamports payer
  let value ← AccountView.lamports page
  SolanaM.require (value <= 0xffffffffffffffff-balance) Err.arithmeticOverflow
  AccountView.setLamports payer (balance+value)
  storeU64 (AccountView.dataPtr page) 0 0xffffffffffffffff
  memset (AccountView.ownerPtr page) 0 48

@[noinline] def run (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (payer,page,ix,pid) ← Input.parse2 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  Owner.check ((← loadU64 ix.ptr 0) == 0x089de72dc9be95ca)
  header payer page pid
  address page pid
  authorized payer page count height
  refund payer page

def closed (input : Ptr) : SolanaM Unit := run input 0

end Program.OrderClose
