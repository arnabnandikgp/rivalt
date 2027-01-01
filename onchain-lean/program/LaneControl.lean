import LaneStartAccess

/-! Clearing side of local-unified book reconfiguration. Only the producer
writes the book. The lane counters advance after the publication is checked. -/
namespace Program.LaneControl
open LeanSVM Owner

@[inline] def find (ctrl lane pid seeds : Ptr) : SolanaM Unit := do
  storeU64 seeds 145 0x74635f72656b616d
  storeU16 seeds 153 0x6c72
  seed seeds 0 (seeds+145) 10
  seed seeds 16 (AccountView.dataPtr lane+46) 32
  let _ ← MakerInit.derive ctrl pid seeds 2
  pure ()

@[noinline] def prepare (lane ix : Ptr) : SolanaM Unit := do
  let l := AccountView.dataPtr lane
  SolanaM.require ((← loadU64 l 158) == (← loadU64 ix 16) && (← loadU64 l 150) == 0) 6014

@[inline] def payload (ix dst : Ptr) : SolanaM Unit := do
  storeU64 dst 0 0x2458964f36838da8
  memcpy (dst+8) (ix+8) 8
  memcpy (dst+16) (ix+24) 469

@[inline] def invoke (owner ctrl book producer seeds msg : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 256
  let metas := buf+40
  let infos := buf+88
  CPI.writeMeta metas owner 0 1
  CPI.writeMeta (metas+16) ctrl 0 1
  CPI.writeMeta (metas+32) book 1 0
  CPI.writeAccountInfo infos owner
  CPI.writeAccountInfo (infos+56) ctrl
  CPI.writeAccountInfo (infos+112) book
  CPI.writeInstruction buf (AccountView.keyPtr producer) metas 3 msg 485
  let rc ← sysInvokeSignedC buf infos 3 (seeds+96) 1
  SolanaM.require (rc == 0) rc

@[noinline] def publication (reg lane book : Ptr) : SolanaM Unit := do
  let r := AccountView.dataPtr reg
  let l := AccountView.dataPtr lane
  let b := AccountView.dataPtr book
  requireKeyEq (AccountView.keyPtr book) (l+78) 6014
  requireKeyEq (AccountView.ownerPtr book) (r+110) 6014
  SolanaM.require ((← AccountView.isWritable book) && !(← AccountView.isExecutable book) &&
    (← AccountView.dataLen book) == 619) 6014
  SolanaM.require ((← loadU64 b 0) == 0xde553e5b23792279 && (← loadU8 b 8) == 1) 6014
  requireKeyEq (b+10) (r+46) 6014
  requireKeyEq (b+106) (l+46) 6014
  SolanaM.require ((← loadU32 b 138) == (← loadU32 r 10)) 6014
  requireKeyEq (b+42) (r+14) 6014

@[noinline] def equal (a b n : Ptr) : SolanaM Unit := do
  let out ← stackAlloc 8
  sysMemcmp a b n out
  SolanaM.require ((← loadU32 out 0) == 0) 6014

@[noinline] def terms (book ix : Ptr) : SolanaM Unit := do
  let b := AccountView.dataPtr book
  equal (b+190) (ix+24) 429
  let epoch ← loadU64 ix 8
  SolanaM.require (epoch != 0xffffffffffffffff) 6010
  SolanaM.require ((← loadU64 b 182) == epoch+1) 6014
  equal (b+142) (ix+453) 40

@[noinline] def advance (lane : Ptr) : SolanaM Unit := do
  let l := AccountView.dataPtr lane
  bump l 158
  bump l 166

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 7) Err.notEnoughAccountKeys
  let (owner,reg,lane,ctrl,producer,code,book,ix,pid) ← Input.parse7 input
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x392b05f56d13d29c)
  requireNonDup owner 2040
  requireSigner owner
  FirmPublish.headers reg lane pid
  requireWritable lane 2000
  requireNonDup ctrl Err.invalidSeeds
  requireNonDup book 2040
  requireWritable book 2000
  FirmPublish.registration owner reg pid
  LaneStartAccess.linked reg producer code
  FirmPublish.lane reg lane pid
  requireKeyEq (AccountView.dataPtr lane+78) (AccountView.keyPtr book) 2001
  let seeds ← stackAlloc 160
  find ctrl lane pid seeds
  SolanaM.require (ix.len >= 493) Err.invalidInstructionData
  SolanaM.require (count == 7) 6000
  ProducerCode.verify producer code (AccountView.dataPtr reg+174)
  prepare lane ix.ptr
  let msg ← stackAlloc 488
  payload ix.ptr msg
  invoke owner ctrl book producer seeds msg
  publication reg lane book
  terms book ix.ptr
  advance lane

end Program.LaneControl
