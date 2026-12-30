import Register

/-! Dispatch on the actual signed selector. The framework decodes the prefix before
allocation, checks surplus accounts after allocation and emits no page event on refusal. -/
namespace Program.RegisterWire
open LeanSVM

def extra (cursor dst remaining : Ptr) (parent : Bool) : SolanaM Unit := do
  if h : remaining = 0 then
    SolanaM.fail 6000
  else
    let next ← AccountView.nextCursor cursor
    let i ← rawLoadU8 next
    SolanaM.require (!(i == 0 || i.toUInt64 == dst || (parent && i == 1))) 2040
    extra next dst (remaining-1) parent
termination_by remaining.toNat
decreasing_by
  have nz : remaining.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e]; rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  change (remaining - 1).toNat < remaining.toNat
  rw [UInt64.toNat_sub_of_le, one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one]; omega)

@[noinline] def root (input n : Ptr) : SolanaM Unit := do
  let (g,l,d,y,ix,pid) ← Input.parse4 input
  if n == 4 then
    Register.root g l d y pid ix.ptr
  else
    Register.prepareRoot g l d y pid ix.ptr <| extra y 2 (n-4) false

@[noinline] def child (input n : Ptr) : SolanaM Unit := do
  let (g,p,d,y,ix,pid) ← Input.parse4 input
  if n == 4 then
    Register.child g p d y pid ix.ptr
  else
    Register.prepareChild g p d y pid ix.ptr <| extra y 2 (n-4) true

@[noinline] def page (input n : Ptr) : SolanaM Unit := do
  let (g,p,d,y,ix,pid) ← Input.parse4 input
  if n == 4 then
    Register.page g p d y pid ix.ptr
  else
    Register.preparePage g p d y pid ix.ptr fun _ => extra y 2 (n-4) true

@[noinline] def cross (input n : Ptr) : SolanaM Unit := do
  let (g,m,d,y,_,pid) ← Input.parse4 input
  if n == 4 then
    Register.cross g m d y pid
  else do
    Register.execution g m d y pid
    extra y 2 (n-4) false

@[noinline] def residual (input n : Ptr) : SolanaM Unit := do
  let (g,d,m,a,y,_,pid) ← Input.parse5 input
  if n == 5 then
    Register.residual g d m a y pid
  else
    Register.prepareResidual g d m a y pid fun _ => extra y 3 (n-5) false

@[noinline] def position (input n : Ptr) : SolanaM Unit := do
  let (g,l,m,p,d,y,_,pid) ← Input.parse6 input
  if n == 6 then
    Register.position g l m p d y pid
  else do
    Register.execution g p d y pid
    extra y 4 (n-6) false

def entry (input : Ptr) : SolanaM Unit := do
  let n ← Input.numAccounts input
  let after ← Input.skipAccounts (Input.firstAccount input) n
  let len ← rawLoadU64 after
  SolanaM.require (len >= 8) Err.invalidInstructionData
  let tag ← rawLoadU64 (after+8)
  if tag == 0x4177c7304478b8f5 then
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 11) Err.invalidInstructionData
    root input n
  else if tag == 0xff84350e102db036 then
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 17) Err.invalidInstructionData
    child input n
  else if tag == 0xc67afa5aa14a6114 then
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 16) Err.invalidInstructionData
    page input n
  else if tag == 0x02acd4e5e0e401e7 then
    SolanaM.require (n >= 4) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    cross input n
  else if tag == 0x0328e865046217c2 then
    SolanaM.require (n >= 5) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    residual input n
  else
    SolanaM.require (tag == 0xbd9db49dfce6034f) Err.invalidInstructionData
    SolanaM.require (n >= 6) Err.notEnoughAccountKeys
    SolanaM.require (len >= 8) Err.invalidInstructionData
    position input n

end Program.RegisterWire
