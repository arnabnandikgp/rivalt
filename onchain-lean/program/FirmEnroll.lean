import FirmPublish
import MakerInit

namespace Program.FirmEnroll
open LeanSVM Owner

@[noinline] def protocol (gov cfg pid : Ptr) : SolanaM Unit := do
  let p := AccountView.dataPtr cfg
  let buf ← stackAlloc 72
  storeU64 buf 32 0x676663
  seed buf 0 (buf+32) 3
  seed buf 16 (p+9) 1
  SolanaM.require ((← createProgramAddress buf 2 pid (buf+40)) == 0) Err.invalidSeeds
  requireKeyEq (buf+40) (AccountView.keyPtr cfg) Err.invalidSeeds
  requireKeyEq (p+10) (AccountView.keyPtr gov) 2001
  SolanaM.require ((← loadU8 p 8) == 7) 6004

@[noinline] def allocate (payer cap book sys pid : Ptr) : SolanaM Unit := do
  -- The initializer checks the payer. System enforces destination writability.
  requireNonDup payer
  requireNonDup book
  requireNonDup sys
  CPI.checkSystemProg sys
  check (← AccountView.isExecutable sys)
  requireKeyEq (AccountView.ownerPtr book) (AccountView.keyPtr sys)
  check ((← AccountView.lamports book) == 0)
  check ((← AccountView.dataLen book) == 0)
  check (!(← AccountView.isExecutable book))
  let buf ← stackAlloc 160
  storeU32 buf 145 0x6d726966
  seed buf 0 (buf+145) 4
  seed buf 16 (AccountView.keyPtr cap) 32
  let bump ← MakerInit.derive book pid buf 2
  Create.invoke payer book sys pid 1750 buf
  Create.init book 0x682b5532f0d36bfc bump
  let b := AccountView.dataPtr book
  memcpy (b+10) (AccountView.keyPtr cap) 32
  memcpy (b+42) (AccountView.keyPtr payer) 32

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  let (gov,owner,cfg,reg,cap,book,sys,ix,pid) ← Input.parse7 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x5e3eb70741725c83)
  requireSigner gov
  requireSigner owner
  requireWritable owner Err.missingRequiredSignature
  FirmPublish.header cfg pid 42 0x288348732b65272d
  FirmPublish.headers reg cap pid
  allocate owner cap book sys pid
  protocol gov cfg pid
  FirmPublish.registration owner reg pid
  FirmPublish.lane reg cap pid
  SolanaM.require (count == 7) 6000
  FirmInstall.replace (AccountView.dataPtr book) (ix.ptr+8) (ix.len-8) 0
    (← loadU64 (AccountView.dataPtr cap) 158)

end Program.FirmEnroll
