import LaneStartAccess

namespace Program.LaneStart
open LeanSVM Owner

open LaneStartAccess

@[inline] def admissible (assigned maximum lots : UInt64) : Bool :=
  assigned <= maximum && lots <= maximum - assigned

@[noinline] def assign (b lots : Ptr) : SolanaM Unit := do
  SolanaM.require (lots > 0 && lots <= 100000000) 6009
  let used ← loadU64 b 60
  SolanaM.require (admissible used (← loadU64 b 42) lots) 6011
  bump b 68
  storeU64 b 60 (used+lots)

@[noinline] def fund (ma pos amount : Ptr) : SolanaM Unit := do
  let m := AccountView.dataPtr ma
  move (m+83) (AccountView.dataPtr pos+45) amount
  let children ← loadU16 m 99
  SolanaM.require (children < 65535) 6011
  storeU16 m 99 (children+1)
  bump m 101

@[noinline] def positionData (ma market pos : Ptr) (pb : UInt8) : SolanaM Unit := do
  Create.init pos 0x3e53b672c047a967 pb
  let p := AccountView.dataPtr pos
  memcpy (p+10) (AccountView.keyPtr ma) 32
  memcpy (p+53) (AccountView.dataPtr market+42) 4
  storeU64 p 129 1

@[noinline] def laneData (reg pos lane book price lots : Ptr) (lb : UInt8) : SolanaM Unit := do
  Create.init lane 0x70a4844a5eb5c000 lb
  let l := AccountView.dataPtr lane
  memcpy (l+10) (AccountView.keyPtr reg) 32
  memcpy (l+42) (AccountView.dataPtr pos+53) 4
  memcpy (l+46) (AccountView.keyPtr pos) 32
  memcpy (l+78) (AccountView.keyPtr book) 32
  memcpy (l+110) (AccountView.keyPtr price) 32
  storeU64 l 142 lots
  storeU64 l 158 1
  storeU64 l 166 1
  storeU8 l 190 1

@[noinline] def logBudget (b m lane amount : Ptr) : SolanaM Unit := do
  let l := AccountView.dataPtr lane
  let buf ← stackAlloc 184
  let e := buf+16
  storeU64 buf 0 e
  storeU64 buf 8 166
  storeU64 e 0 0xb662c603ab6b79d6
  storeU8 e 8 7
  storeU64 e 9 (← getClockSlot)
  memcpy (e+17) (m+10) 32
  memcpy (e+49) (l+42) 4
  memcpy (e+53) (AccountView.keyPtr lane) 32
  memcpy (e+85) (l+46) 32
  storeU64 e 117 (← loadU64 l 166)
  storeU64 e 125 (← loadU64 b 52)
  storeU8 e 133 (← loadU8 l 190)
  storeU64 e 134 (← loadU64 l 142)
  storeU64 e 142 (← loadU64 l 150)
  storeU64 e 150 amount
  storeU64 e 158 (← loadU64 b 60)
  sysLogData buf 1

@[inline] def headers (gov owner cfg reg ma market budget pid : Ptr) : SolanaM Unit := do
  requireNonDup gov 2040
  requireNonDup owner 2040
  requireSigner gov
  requireSigner owner
  requireWritable owner Err.missingRequiredSignature
  FirmPublish.header cfg pid 42 0x288348732b65272d
  FirmPublish.header reg pid 215 0x420dd5c7976ac4e7
  MakerExit.header ma pid 1698 0x30a1c450c38e1198
  FirmPublish.header market pid 83 0x9ac6e30037d5bedb
  MakerExit.header budget pid 76 0x462906f4ce9d4e28

def entry (input : Ptr) : SolanaM Unit := do
  let count ← Input.numAccounts input
  SolanaM.require (count >= 14) Err.notEnoughAccountKeys
  let (gov,owner,cfg,reg,ma,market,budget,pos,lane,ix,pid) ← Input.parse9 input
  let producer ← AccountView.nextCursor lane
  let code ← AccountView.nextCursor producer
  let book ← AccountView.nextCursor code
  let price ← AccountView.nextCursor book
  let sys ← AccountView.nextCursor price
  SolanaM.require (ix.len >= 8) Err.invalidInstructionData
  check ((← loadU64 ix.ptr 0) == 0x89ebd5480fd886d5)
  headers gov owner cfg reg ma market budget pid
  requireNonDup pos 2040
  requireNonDup lane 2040
  requireNonDup sys 2007
  let pb ← newPosition owner pos sys pid ma market
  let lb ← newLane owner lane sys pid reg market
  FirmEnroll.protocol gov cfg pid
  linked reg producer code
  identities owner reg ma market budget pid
  SolanaM.require (ix.len >= 24) Err.invalidInstructionData
  SolanaM.require (count == 14) 6000
  ProducerCode.verify producer code (AccountView.dataPtr reg+174)
  let lots ← loadU64 ix.ptr 16
  assign (AccountView.dataPtr budget) lots
  bookBinding reg market pos book
  priceBinding reg book price
  let amount ← loadU64 ix.ptr 8
  fund ma pos amount
  positionData ma market pos pb
  laneData reg pos lane book price lots lb
  emit ma ma pos amount 2
  logBudget (AccountView.dataPtr budget) (AccountView.dataPtr ma) lane amount

end Program.LaneStart
