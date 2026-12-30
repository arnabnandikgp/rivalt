import Create

/-! Schema-7 creation entry. Decode only the arguments requested by the account
context before attempting the allocations. Check the full payload and surplus
slots before the handler stores anything. The three indices denote the non-payer
writable slots, padded with zero (the payer) where fewer are used. -/
namespace Program.CreateWire
open LeanSVM

def extra (cursor remaining : Ptr) (a b c : UInt8) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (!(i == 0 || i == a || i == b || i == c)) 2040
    extra next (remaining-1) a b c
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

def stop (cursor n len required : Ptr) (a b c : UInt8) : SolanaM Unit := do
  SolanaM.require (len >= required) Err.invalidInstructionData
  extra cursor n a b c

@[noinline] def protocol (input n len : Ptr) : SolanaM Unit := do
  let (g,d,y,_,pid) ← Input.parse3 input
  if n == 3 && len >= 8 then
    Create.protocol g d y pid
  else
    Create.prepareProtocol g d y pid fun _ =>
      stop y (n-3) len 8 1 0 0

@[noinline] def margin (input n len : Ptr) : SolanaM Unit := do
  let (g,d,a,y,ix,pid) ← Input.parse4 input
  if n == 4 && len >= 13 then
    Create.margin g d a y pid ix.ptr
  else
    Create.prepareMargin g a y pid ix.ptr fun _ =>
      stop y (n-4) len 13 2 0 0

@[noinline] def isolated (input n len : Ptr) : SolanaM Unit := do
  let (g,m,a,d,y,ix,pid) ← Input.parse5 input
  if n == 5 && len >= 10 then
    Create.isolated g m a d y pid ix.ptr
  else
    Create.prepareIsolated g m a d y pid ix.ptr fun _ =>
      stop y (n-5) len 10 1 3 0

@[noinline] def layout (input n len : Ptr) : SolanaM Unit := do
  let (g,p,m,d,y,ix,pid) ← Input.parse5 input
  if n == 5 && len >= 26 then
    Create.layout g p m d y pid ix.ptr
  else
    Create.prepareLayout g p m d y pid fun _ =>
      stop y (n-5) len 26 3 0 0

@[noinline] def signing (input n len : Ptr) : SolanaM Unit := do
  let (g,p,d,a,y,ix,pid) ← Input.parse5 input
  Govern.authority g p d pid
  if n == 5 && len >= 40 then
    Create.signing g d a y pid ix.ptr
  else
    Create.prepareSigning g d a y pid fun _ =>
      stop y (n-5) len 40 3 0 0

@[noinline] def grant (input n len : Ptr) : SolanaM Unit := do
  let (g,p,d,m,a,y,ix,pid) ← Input.parse6 input
  Govern.authority g p d pid
  if n == 6 && len >= 49 then
    Create.grant g d m a y pid ix.ptr
  else
    Create.prepareGrant g d m a y pid ix.ptr fun _ =>
      stop y (n-6) len 49 4 0 0

@[noinline] def listing (input n len : Ptr) : SolanaM Unit := do
  let (g,p,d,m,a,y,ix,pid) ← Input.parse6 input
  Govern.authority g p d pid
  if n == 6 && len >= 13 then
    Create.listing g d m a y pid ix.ptr
  else
    Create.prepareListing g d m a y pid ix.ptr fun _ _ =>
      stop y (n-6) len 13 2 3 4

@[noinline] def domain (input n len : Ptr) : SolanaM Unit := do
  let (g,p,mint,d,auth,vault,ledger,token,y,ix,pid) ← Input.parse9 input
  if n == 9 && len >= 10 then
    Create.collateral g p mint d auth vault ledger token y pid ix.ptr
  else
    Create.prepareDomain g p mint d auth vault ledger token y pid ix.ptr fun _ _ _ _ =>
      stop y (n-9) len 10 3 5 6

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  if tag == 0x5bca92866afce9bc then
    SolanaM.require (n >= 3) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    protocol input n len
  else if tag == 0x4403c0a468489b13 then
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 13) Err.invalidInstructionData
    margin input n len
  else if tag == 0x946ec909e75b83c8 then
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 10) Err.invalidInstructionData
    isolated input n len
  else if tag == 0x54227b0d47555301 then
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    layout input n len
  else if tag == 0xd57e4b4233a2533e then
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    signing input n len
  else if tag == 0xfdec21520f80eada then
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 41) Err.invalidInstructionData
    grant input n len
  else if tag == 0x204371be35035da1 then
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 12) Err.invalidInstructionData
    listing input n len
  else do
    SolanaM.require (tag == 0xa5dbea3ff765b77c) Err.invalidInstructionData
    SolanaM.require (n >= 9) Err.notEnoughAccountKeys
    SolanaM.require (len >= 10) Err.invalidInstructionData
    domain input n len

end Program.CreateWire
