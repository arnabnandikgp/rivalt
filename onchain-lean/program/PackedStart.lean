import PackedRead

/-! Creation of either isolated order page in the local unified profile.
Height is a runtime service, as for individual initialization. -/
namespace Program.PackedStart
open LeanSVM Owner

@[noinline] def headers (payer ma pos dst sys pid : Ptr) : SolanaM Unit := do
  requireSigner payer
  requireWritable payer Err.missingRequiredSignature
  FirmPublish.header ma pid 1698 0x30a1c450c38e1198
  check ((← loadU32 (AccountView.dataPtr ma) 150) <= 16)
  requireNonDup pos (if (← rawLoadU8 pos) == 1 then Err.invalidAccountData else 2040)
  FirmPublish.header pos pid 157 0x3e53b672c047a967
  requireNonDup dst 2040
  let marker ← rawLoadU8 sys
  requireNonDup sys (if marker == 1 || marker == 2 then 2007 else 2040)

@[noinline] def allocate (payer ma pos dst sys pid ix : Ptr) : SolanaM UInt8 := do
  ProducerEnroll.fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x765f73726564726f
  storeU8 buf 153 49
  seed buf 0 (buf+145) 9
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (AccountView.keyPtr pos) 32
  seed buf 48 (ix+8) 1
  let b ← MakerInit.derive dst pid buf 4
  Create.invoke payer dst sys pid 6349 buf
  return b

@[noinline] def position (ma pos pid : Ptr) : SolanaM Unit := do
  let a := AccountView.dataPtr pos
  let buf ← stackAlloc 120
  storeU64 buf 80 0x6f7369
  seed buf 0 (buf+80) 3
  seed buf 16 (AccountView.keyPtr ma) 32
  seed buf 32 (a+53) 4
  seed buf 48 (a+42) 2
  seed buf 64 (a+9) 1
  SolanaM.require ((← createProgramAddress buf 5 pid (buf+88)) == 0) Err.invalidSeeds
  requireKeyEq (buf+88) (AccountView.keyPtr pos) Err.invalidSeeds
  requireKeyEq (a+10) (AccountView.keyPtr ma) 6005
  SolanaM.require ((← loadU8 a 8) == 7 && (← loadU8 a 44) == 0) 6005

@[noinline] def sibling (other ma pos pid : Ptr) (number : UInt8) : SolanaM Unit := do
  requireNonDup other 6004
  requireKeyEq (AccountView.ownerPtr other) pid 6004
  SolanaM.require (!(← AccountView.isExecutable other) && (← AccountView.dataLen other) == 6349) 6004
  let a := AccountView.dataPtr other
  SolanaM.require ((← loadU64 a 0) == 0xcb1bdbbd451a106e) 6004
  let i ← loadU8 a 106
  SolanaM.require ((← loadU8 a 8) == 1 && i < 2 && i != number) 6025
  requireKeyEq (a+10) (AccountView.keyPtr ma) 6025
  requireKeyEq (a+42) (AccountView.keyPtr pos) 6025
  let buf ← stackAlloc 120
  storeU64 buf 64 0x765f73726564726f
  storeU8 buf 72 49
  seed buf 0 (buf+64) 9
  seed buf 16 (a+10) 32
  seed buf 32 (a+42) 32
  seed buf 48 (a+106) 1
  SolanaM.require ((← tryFindProgramAddress buf 4 pid (buf+80) (buf+112)) == 0) 6025
  requireKeyEq (buf+80) (AccountView.keyPtr other) 6025
  SolanaM.require ((← loadU8 buf 112) == (← loadU8 a 9)) 6025
  PackedRead.scan a (AccountView.dataPtr pos) (← loadU16 a 107).toUInt64 16 0 0

@[noinline] def explain (sys ma pos pid count : Ptr) (number : UInt8) : SolanaM Unit := do
  let a := AccountView.dataPtr pos
  if count == 5 then
    SolanaM.require ((← loadU32 a 145) == 0 && (← loadU64 a 137) == 0) 6012
  else
    let other ← AccountView.nextCursor sys
    let mark ← rawLoadU8 other
    SolanaM.require (mark != 0 && mark != 3) 2040
    SolanaM.require (count == 6) 6028
    sibling other ma pos pid number

@[noinline] def write (payer ma pos dst ix : Ptr) (b : UInt8) : SolanaM Unit := do
  let a := AccountView.dataPtr dst
  storeU64 a 0 0xcb1bdbbd451a106e
  storeU8 a 8 1
  storeU8 a 9 b
  memcpy (a+10) (AccountView.keyPtr ma) 32
  memcpy (a+42) (AccountView.keyPtr pos) 32
  memcpy (a+74) (AccountView.keyPtr payer) 32
  memcpy (a+106) (ix+8) 1

@[noinline] def run (input height : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (payer,ma,pos,dst,sys,ix,pid) ← Input.parse5 input
  SolanaM.require (ix.len >= 9) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0xbf599cb12ce03ee3)
  headers payer ma pos dst sys pid
  let b ← allocate payer ma pos dst sys pid ix.ptr
  OrderStart.marginKey ma pid
  OrderStart.current (AccountView.dataPtr ma)
  SolanaM.require ((← loadU8 (AccountView.dataPtr ma) 78) == 0) 6006
  position ma pos pid
  SolanaM.require (height == 1) 6025
  let number ← loadU8 ix.ptr 8
  SolanaM.require (number < 2) 6011
  OrderStart.grant (AccountView.keyPtr payer) (AccountView.dataPtr ma)
  explain sys ma pos pid count number
  write payer ma pos dst ix.ptr b

end Program.PackedStart
