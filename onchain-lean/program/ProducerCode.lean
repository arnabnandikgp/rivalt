import Owner

/-! Shared maker identity and upgradeable loader checks for the clearing program.
Hash the entire linked ProgramData account, including its loader header. -/
namespace Program.ProducerCode
open LeanSVM

@[noinline] def same (p a b c d : Ptr) : SolanaM Bool := do
  return (← loadU64 p 0) == a && (← loadU64 p 8) == b &&
    (← loadU64 p 16) == c && (← loadU64 p 24) == d

@[noinline] def producer (p : Ptr) : SolanaM Bool := do
  let a ← same p 0x0ca896419b1190f3 0x107f87bf6b88b1bf 0x3107511c1894a784 0xf96761022de3f3b3
  let b ← same p 0xf529812e61496cf9 0xcd28f5f77dd8275d 0x2b10f1c9be5a65f3 0x35b8cd5503320b5b
  return a || b

@[noinline] def loader (p : Ptr) : SolanaM Bool :=
  same (AccountView.ownerPtr p) 0xb0a1884e91f6a802 0x2bae63f73e1510e2 0xd224c1163db9c200 0x00008004107a53c0

@[noinline] def members (p d : Ptr) : SolanaM Unit := do
  SolanaM.require ((← producer (AccountView.keyPtr p)) && (← AccountView.isExecutable p) &&
    (← loader p) && (← loader d) && !(← AccountView.isExecutable d)) 6014

@[noinline] def format (p d : Ptr) : SolanaM Ptr := do
  SolanaM.require ((← AccountView.dataLen p) == 36) 6014
  SolanaM.require ((← loadU32 (AccountView.dataPtr p) 0) == 2) 6014
  requireKeyEq (AccountView.dataPtr p+4) (AccountView.keyPtr d) 6014
  let n ← AccountView.dataLen d
  SolanaM.require (45 < n && n <= 1048576) 6014
  SolanaM.require ((← loadU32 (AccountView.dataPtr d) 0) == 3) 6014
  return n

@[noinline] def approved (src n expected : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 48
  Owner.seed buf 0 src n
  Owner.check ((← sha256 buf 1 (buf+16)) == 0)
  requireKeyEq (buf+16) expected 6015

/-- The enclosing account parser handles duplicate markers. -/
@[noinline] def verify (p d expected : Ptr) : SolanaM Unit := do
  members p d
  let n ← format p d
  approved (AccountView.dataPtr d) n expected

end Program.ProducerCode
