import ProducerCode
import FirmEnroll

namespace Program.ProducerEnroll
open LeanSVM Owner

@[inline] def fresh (dst sys : Ptr) : SolanaM Unit := do
  requireNonDup dst
  requireNonDup sys
  CPI.checkSystemProg sys
  check (← AccountView.isExecutable sys)
  requireKeyEq (AccountView.ownerPtr dst) (AccountView.keyPtr sys)
  check ((← AccountView.lamports dst) == 0)
  check ((← AccountView.dataLen dst) == 0)
  check (!(← AccountView.isExecutable dst))

@[noinline] def newMargin (payer dst sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x6e696772616d
  seed buf 0 (buf+145) 6
  seed buf 16 (AccountView.keyPtr payer) 32
  seed buf 32 (ix+8) 4
  let b ← MakerInit.derive dst pid buf 3
  Create.invoke payer dst sys pid 1698 buf
  return b

@[noinline] def newRegistration (payer dst sys pid ix : Ptr) : SolanaM UInt8 := do
  fresh dst sys
  let buf ← stackAlloc 160
  storeU64 buf 145 0x72656b616d
  seed buf 0 (buf+145) 5
  seed buf 16 (ix+8) 4
  let b ← MakerInit.derive dst pid buf 2
  Create.invoke payer dst sys pid 215 buf
  return b

@[noinline] def domain (acc pid : Ptr) : SolanaM Unit := do
  let d := AccountView.dataPtr acc
  let buf ← stackAlloc 88
  storeU64 buf 48 0x6e69616d6f64
  seed buf 0 (buf+48) 6
  seed buf 16 (d+10) 2
  seed buf 32 (d+9) 1
  SolanaM.require ((← createProgramAddress buf 3 pid (buf+56)) == 0) Err.invalidSeeds
  requireKeyEq (buf+56) (AccountView.keyPtr acc) Err.invalidSeeds
  SolanaM.require ((← loadU8 d 8) == 7) 6004

@[noinline] def writeMargin (dst dom owner ix : Ptr) (b : UInt8) : SolanaM Unit := do
  Create.init dst 0x30a1c450c38e1198 b
  let out := AccountView.dataPtr dst
  memcpy (out+10) (AccountView.keyPtr dom) 32
  memcpy (out+42) (AccountView.keyPtr owner) 32
  memcpy (out+74) (ix+8) 4
  storeU8 out 79 1
  storeU64 out 101 1

@[noinline] def writeRegistration (dst margin producer code ix : Ptr) : SolanaM Unit := do
  let out := AccountView.dataPtr dst
  memcpy (out+10) (ix+8) 4
  memcpy (out+14) (AccountView.dataPtr margin+10) 64
  memcpy (out+78) (AccountView.keyPtr margin) 32
  memcpy (out+110) (AccountView.keyPtr producer) 32
  memcpy (out+142) (AccountView.keyPtr code) 32
  memcpy (out+174) (ix+12) 32
  storeU64 out 206 1
  storeU8 out 214 1

/-- A duplicate slot does not carry the signer's or destination's own header.
Read the marker before the first allocation. Producer identity is checked later. -/
@[inline] def originals (gov owner cfg dom margin reg sys : Ptr) : SolanaM Unit := do
  requireNonDup gov 2040
  requireNonDup owner 2040
  requireNonDup margin 2040
  requireNonDup reg 2040
  requireNonDup cfg 2040
  requireNonDup dom Err.invalidAccountData
  requireNonDup sys 2007

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (gov,owner,cfg,dom,margin,reg,producer,code,sys,ix,pid) ← Input.parse9 input
  SolanaM.require (ix.len >= 12) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x0be1211fea38fd94)
  originals gov owner cfg dom margin reg sys
  requireSigner gov
  requireSigner owner
  requireWritable owner Err.missingRequiredSignature
  FirmPublish.header cfg pid 42 0x288348732b65272d
  FirmPublish.header dom pid 82 0x1b7329923fe7bfa7
  let mb ← newMargin owner margin sys pid ix.ptr
  let rb ← newRegistration owner reg sys pid ix.ptr
  FirmEnroll.protocol gov cfg pid
  domain dom pid
  SolanaM.require (ix.len >= 44) Err.invalidInstructionData
  SolanaM.require (count == 9) 6000
  requireNonDup producer 6014
  requireNonDup code 6014
  ProducerCode.verify producer code (ix.ptr+12)
  writeMargin margin dom owner ix.ptr mb
  Create.init reg 0x420dd5c7976ac4e7 rb
  writeRegistration reg margin producer code ix.ptr

end Program.ProducerEnroll
